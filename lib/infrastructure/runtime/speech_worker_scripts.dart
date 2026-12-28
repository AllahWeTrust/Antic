// First-party local Python Speech worker scripts (Whisper Large V3, VoxCPM2,
// SeamlessM4T v2, and Piper TTS).
//
// All run strictly on loopback (`127.0.0.1`) inside ANTIC's isolated Python
// virtual environments so local neural STT & TTS work offline on Windows,
// macOS, and Linux (Desktop + Headless VPS) with zero external installation.

const String kAnticWhisperWorkerScript = r'''
import argparse
import io
import json
import os
import re
import sys
import tempfile
import threading
import traceback
from email.parser import BytesParser
from email.policy import default as email_default_policy
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

os.environ.setdefault("HF_HUB_DISABLE_PROGRESS_BARS", "1")
os.environ.setdefault("HF_HUB_DISABLE_XET", "1")
os.environ.setdefault("PYTHONIOENCODING", "utf-8")
os.environ.setdefault("PYTHONUTF8", "1")


def _register_cuda_dll_dirs():
    if os.name != "nt":
        return
    script_dir = os.path.dirname(os.path.abspath(__file__))
    runtimes_dir = os.path.dirname(script_dir)
    candidates = [
        os.path.join(script_dir, "venv", "Lib", "site-packages", "nvidia", "cublas", "bin"),
        os.path.join(script_dir, "venv", "Lib", "site-packages", "nvidia", "cudnn", "bin"),
        os.path.join(script_dir, "venv", "Lib", "site-packages", "torch", "lib"),
        os.path.join(runtimes_dir, "antic-diffusers-v1", "python", "Lib", "site-packages", "torch", "lib"),
        os.path.join(runtimes_dir, "speech-voxcpm2", "venv", "Lib", "site-packages", "torch", "lib"),
        os.path.join(runtimes_dir, "speech-seamless", "venv", "Lib", "site-packages", "torch", "lib"),
    ]
    seen = set()
    for d in candidates:
        if d not in seen and os.path.isdir(d):
            seen.add(d)
            try:
                os.add_dll_directory(d)
            except Exception:
                pass
            if d not in os.environ.get("PATH", ""):
                os.environ["PATH"] = d + os.pathsep + os.environ.get("PATH", "")


_register_cuda_dll_dirs()

from faster_whisper import WhisperModel

MODEL_LOCK = threading.Lock()
LOADED_MODEL = None
LOADED_NAME = ""
LOADED_DEVICE = ""
DEFAULT_MODEL = "large-v3"
SERVER_REF = None
MODEL_STATE = "not_loaded"  # not_loaded | downloading | loading | ready | error
MODEL_ERROR = ""
DOWNLOAD_THREAD = None

EXPECTED_SIZE_MB = {
    "large-v3": 3094.0,
    "large-v3-turbo": 1620.0,
    "medium": 1530.0,
    "small": 484.0,
    "base": 145.0,
    "tiny": 75.0,
}


def _repo_id_for(name: str) -> str:
    if "/" in name:
        return name
    return f"Systran/faster-whisper-{name}"


def _cache_dir_for(repo_id: str) -> str:
    hub = os.path.join(
        os.environ.get("HF_HOME", os.path.join(os.path.expanduser("~"), ".cache", "huggingface")),
        "hub",
    )
    return os.path.join(hub, "models--" + repo_id.replace("/", "--"))


def _cached_bytes_mb(name: str) -> float:
    cdir = _cache_dir_for(_repo_id_for(name))
    blobs = os.path.join(cdir, "blobs")
    if not os.path.isdir(blobs):
        return 0.0
    total = 0
    for fn in os.listdir(blobs):
        fp = os.path.join(blobs, fn)
        try:
            if os.path.isfile(fp):
                total += os.path.getsize(fp)
        except OSError:
            pass
    return round(total / (1024 * 1024), 1)


def _weights_cached_locally(name: str) -> bool:
    cdir = _cache_dir_for(_repo_id_for(name))
    snaps = os.path.join(cdir, "snapshots")
    if not os.path.isdir(snaps):
        return False
    for rev in os.listdir(snaps):
        rdir = os.path.join(snaps, rev)
        mbin = os.path.join(rdir, "model.bin")
        if os.path.isfile(mbin) and os.path.getsize(mbin) > 10 * 1024 * 1024:
            return True
    return False


def _choose_cuda_compute_type() -> str:
    try:
        import torch
        if torch.cuda.is_available():
            free_b, _ = torch.cuda.mem_get_info()
            free_mb = free_b / (1024 * 1024)
            # 4-6 GB GPUs (e.g. RTX 3050): int8_float16 cuts large-v3 VRAM in half (~1.7 GB)
            return "int8_float16" if free_mb < 6000 else "float16"
    except Exception:
        pass
    return "int8_float16"


def _load_model_locked(target: str, force_cpu: bool = False, local_only: bool = False):
    global LOADED_MODEL, LOADED_NAME, LOADED_DEVICE, MODEL_STATE, MODEL_ERROR
    if (
        LOADED_MODEL is not None
        and LOADED_NAME == target
        and (not force_cpu or LOADED_DEVICE == "cpu")
    ):
        MODEL_STATE = "ready"
        return LOADED_MODEL

    MODEL_STATE = "loading" if _weights_cached_locally(target) else "downloading"
    MODEL_ERROR = ""
    if not force_cpu:
        try:
            import ctranslate2
            if ctranslate2.get_cuda_device_count() > 0:
                ctype = _choose_cuda_compute_type()
                LOADED_MODEL = WhisperModel(
                    target,
                    device="cuda",
                    compute_type=ctype,
                    local_files_only=local_only,
                )
                LOADED_NAME = target
                LOADED_DEVICE = "cuda"
                MODEL_STATE = "ready"
                return LOADED_MODEL
        except Exception as e:
            if local_only:
                pass
            else:
                MODEL_ERROR = str(e)
    LOADED_MODEL = WhisperModel(
        target,
        device="cpu",
        compute_type="int8",
        local_files_only=local_only,
    )
    LOADED_NAME = target
    LOADED_DEVICE = "cpu"
    MODEL_STATE = "ready"
    MODEL_ERROR = ""
    return LOADED_MODEL


def _ensure_background_download(target: str):
    global DOWNLOAD_THREAD, MODEL_STATE, MODEL_ERROR
    if DOWNLOAD_THREAD is not None and DOWNLOAD_THREAD.is_alive():
        return
    if _weights_cached_locally(target):
        return
    MODEL_STATE = "downloading"
    MODEL_ERROR = ""

    def _run():
        global MODEL_STATE, MODEL_ERROR
        try:
            from huggingface_hub import snapshot_download
            snapshot_download(repo_id=_repo_id_for(target))
            with MODEL_LOCK:
                _load_model_locked(target, force_cpu=False, local_only=True)
        except Exception as exc:
            MODEL_STATE = "error"
            MODEL_ERROR = str(exc)

    DOWNLOAD_THREAD = threading.Thread(target=_run, daemon=True)
    DOWNLOAD_THREAD.start()


def _get_model(model_name: str, force_cpu: bool = False):
    target = (model_name or DEFAULT_MODEL).strip() or DEFAULT_MODEL
    if target in ("whisper-1", "gpt-4o-transcribe", "gpt-4o-mini-transcribe"):
        target = DEFAULT_MODEL
    if not _weights_cached_locally(target):
        _ensure_background_download(target)
        dl = _cached_bytes_mb(target)
        tot = EXPECTED_SIZE_MB.get(target, 3094.0)
        raise RuntimeError(
            f"DOWNLOADING:Whisper ({target}) model weights are still downloading ({dl:.0f} / {tot:.0f} MB). "
            f"Wait for download completion in App Settings → Speech Engines, or edit the Whisper connection's Model ID to a smaller model (e.g. tiny, base, small)."
        )
    with MODEL_LOCK:
        return _load_model_locked(target, force_cpu=force_cpu, local_only=True)


def _parse_multipart(content_type: str, body: bytes):
    raw_msg = f"Content-Type: {content_type}\r\nMIME-Version: 1.0\r\n\r\n".encode("utf-8") + body
    msg = BytesParser(policy=email_default_policy).parsebytes(raw_msg)
    fields = {}
    files = {}
    filenames = {}
    if msg.is_multipart():
        for part in msg.iter_parts():
            disp = part.get("Content-Disposition", "")
            m_name = re.search(r'name="([^"]+)"', disp)
            if not m_name:
                continue
            name = m_name.group(1)
            payload = part.get_payload(decode=True) or b""
            m_fn = re.search(r'filename="([^"]+)"', disp)
            if m_fn:
                files[name] = payload
                filenames[name] = m_fn.group(1)
            else:
                fields[name] = payload.decode("utf-8", errors="replace").strip()
    return fields, files, filenames


class WhisperHandler(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass

    def _send_json(self, code: int, payload: dict):
        raw = json.dumps(payload).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def do_GET(self):
        if self.path in ("/health", "/v1/health"):
            ready = LOADED_MODEL is not None or _weights_cached_locally(DEFAULT_MODEL)
            status = "ready" if ready else MODEL_STATE
            cached_models = [
                m for m in EXPECTED_SIZE_MB.keys() if _weights_cached_locally(m)
            ]
            self._send_json(200, {
                "ok": True,
                "engine": "faster-whisper",
                "default_model": DEFAULT_MODEL,
                "loaded_model": LOADED_NAME,
                "device": LOADED_DEVICE,
                "weights_ready": ready,
                "cached_models": cached_models,
                "status": status,
                "downloaded_mb": _cached_bytes_mb(DEFAULT_MODEL),
                "total_mb": EXPECTED_SIZE_MB.get(DEFAULT_MODEL, 3094.0),
                "error": MODEL_ERROR,
            })
            return
        if self.path in ("/v1/models", "/models"):
            self._send_json(200, {
                "object": "list",
                "data": [
                    {"id": "large-v3", "object": "model"},
                    {"id": "large-v3-turbo", "object": "model"},
                    {"id": "medium", "object": "model"},
                    {"id": "small", "object": "model"},
                    {"id": "base", "object": "model"},
                    {"id": "tiny", "object": "model"},
                ],
            })
            return
        self._send_json(404, {"error": "Not found"})

    def do_POST(self):
        if self.path == "/shutdown":
            self._send_json(200, {"ok": True})
            threading.Thread(target=lambda: SERVER_REF.shutdown(), daemon=True).start()
            return
        if self.path == "/warmup":
            _ensure_background_download(DEFAULT_MODEL)
            self._send_json(200, {"ok": True, "status": MODEL_STATE})
            return
        if self.path not in ("/v1/audio/transcriptions", "/audio/transcriptions", "/inference"):
            self._send_json(404, {"error": "Not found"})
            return
        try:
            ctype = self.headers.get("Content-Type", "")
            clen = int(self.headers.get("Content-Length", "0"))
            raw_body = self.rfile.read(clen) if clen > 0 else b""
            audio_bytes = b""
            audio_ext = ".wav"
            language = None
            model_name = DEFAULT_MODEL

            if "multipart/form-data" in ctype:
                fields, files, filenames = _parse_multipart(ctype, raw_body)
                audio_bytes = files.get("file", b"")
                fn = filenames.get("file", "")
                if fn and "." in fn:
                    ext = "." + fn.rsplit(".", 1)[-1].lower()
                    if re.match(r"^\.[a-z0-9]{2,5}$", ext):
                        audio_ext = ext
                val_lang = (fields.get("language") or "").strip()
                if val_lang and val_lang.lower() != "auto":
                    language = val_lang.split("-")[0].lower()
                val_model = (fields.get("model") or "").strip()
                if val_model:
                    model_name = val_model
            else:
                audio_bytes = raw_body

            if not audio_bytes:
                self._send_json(400, {"error": "No audio bytes provided."})
                return

            with tempfile.NamedTemporaryFile(suffix=audio_ext, delete=False) as tf:
                tf.write(audio_bytes)
                tmp_path = tf.name
            try:
                def _run_transcribe(mdl, use_vad: bool):
                    segs, info = mdl.transcribe(
                        tmp_path,
                        language=language,
                        vad_filter=use_vad,
                    )
                    seg_list = list(segs)
                    txt = " ".join(s.text.strip() for s in seg_list if s.text).strip()
                    return txt, info

                try:
                    model = _get_model(model_name, force_cpu=False)
                    text, info = _run_transcribe(model, True)
                except Exception as gpu_err:
                    err_s = str(gpu_err)
                    if err_s.startswith("DOWNLOADING:"):
                        self._send_json(503, {"error": err_s[12:]})
                        return
                    low = err_s.lower()
                    if (
                        LOADED_DEVICE == "cuda"
                        or "cublas" in low
                        or "cudnn" in low
                        or "cuda" in low
                        or "out of memory" in low
                        or "dll" in low
                    ):
                        model = _get_model(model_name, force_cpu=True)
                        text, info = _run_transcribe(model, True)
                    else:
                        raise

                if not text:
                    text, info = _run_transcribe(model, False)

                self._send_json(200, {
                    "text": text,
                    "language": getattr(info, "language", language or ""),
                    "language_probability": float(getattr(info, "language_probability", 0.0)),
                    "duration": float(getattr(info, "duration", 0.0)),
                    "model": LOADED_NAME or model_name,
                    "device": LOADED_DEVICE,
                })
            finally:
                try:
                    os.unlink(tmp_path)
                except OSError:
                    pass
        except Exception as exc:
            self._send_json(500, {
                "error": str(exc),
                "trace": traceback.format_exc(limit=3),
            })


def main():
    global SERVER_REF, DEFAULT_MODEL
    parser = argparse.ArgumentParser()
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=18430)
    parser.add_argument("--model", default="large-v3")
    args = parser.parse_args()
    DEFAULT_MODEL = args.model
    SERVER_REF = ThreadingHTTPServer((args.host, args.port), WhisperHandler)
    print(f"[antic-whisper] Listening on http://{args.host}:{args.port}", flush=True)
    if not _weights_cached_locally(DEFAULT_MODEL):
        _ensure_background_download(DEFAULT_MODEL)
    try:
        SERVER_REF.serve_forever()
    finally:
        SERVER_REF.server_close()


if __name__ == "__main__":
    main()
''';

const String kAnticVoxCpm2WorkerScript = r'''
import argparse
import io
import json
import os
import threading
import traceback
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

os.environ.setdefault("HF_HUB_DISABLE_PROGRESS_BARS", "1")
os.environ.setdefault("HF_HUB_DISABLE_XET", "1")
os.environ.setdefault("PYTHONIOENCODING", "utf-8")
os.environ.setdefault("PYTHONUTF8", "1")

MODEL_LOCK = threading.Lock()
LOADED_MODEL = None
LOADED_DEVICE = ""
MODEL_ID = "openbmb/VoxCPM2"
SERVER_REF = None
MODEL_STATE = "not_loaded"  # not_loaded | downloading | loading | ready | error
MODEL_ERROR = ""
DOWNLOAD_THREAD = None
TOTAL_MB = 4731.0


def _cache_dir_for(repo_id: str) -> str:
    hub = os.path.join(
        os.environ.get("HF_HOME", os.path.join(os.path.expanduser("~"), ".cache", "huggingface")),
        "hub",
    )
    return os.path.join(hub, "models--" + repo_id.replace("/", "--"))


def _cached_bytes_mb() -> float:
    blobs = os.path.join(_cache_dir_for(MODEL_ID), "blobs")
    if not os.path.isdir(blobs):
        return 0.0
    total = 0
    for fn in os.listdir(blobs):
        fp = os.path.join(blobs, fn)
        try:
            if os.path.isfile(fp):
                total += os.path.getsize(fp)
        except OSError:
            pass
    return round(total / (1024 * 1024), 1)


def _weights_cached_locally() -> bool:
    snaps = os.path.join(_cache_dir_for(MODEL_ID), "snapshots")
    if not os.path.isdir(snaps):
        return False
    for rev in os.listdir(snaps):
        rdir = os.path.join(snaps, rev)
        if not os.path.isdir(rdir):
            continue
        # VoxCPM2 ships audiovae.pth (~360MB) AND model.safetensors (~4.5GB).
        # Require the main model weights file, not just the VAE!
        for main_fn in ("model.safetensors", "pytorch_model.bin", "model.bin"):
            fp = os.path.join(rdir, main_fn)
            if os.path.isfile(fp) and os.path.getsize(fp) > 500 * 1024 * 1024:
                return True
    return False


def _load_model_locked():
    global LOADED_MODEL, LOADED_DEVICE, MODEL_STATE, MODEL_ERROR
    if LOADED_MODEL is not None:
        MODEL_STATE = "ready"
        return LOADED_MODEL
    import torch
    from voxcpm import VoxCPM

    MODEL_STATE = "loading"
    MODEL_ERROR = ""
    free_mb = 0
    if torch.cuda.is_available():
        try:
            free_b, _ = torch.cuda.mem_get_info()
            free_mb = free_b / (1024 * 1024)
        except Exception:
            free_mb = 0

    try:
        # Guard <=6 GB GPUs (e.g. RTX 3050 4GB) against silent CUDA OOM, and
        # skip ModelScope denoiser download + Windows torch.compile stalls.
        if free_mb < 6000:
            LOADED_MODEL = VoxCPM.from_pretrained(
                MODEL_ID,
                load_denoiser=False,
                local_files_only=True,
                optimize=False,
                device="cpu",
            )
            LOADED_DEVICE = "cpu"
        else:
            LOADED_MODEL = VoxCPM.from_pretrained(
                MODEL_ID,
                load_denoiser=False,
                local_files_only=True,
                optimize=False,
                device="cuda",
            )
            LOADED_DEVICE = "cuda"
        MODEL_STATE = "ready"
        return LOADED_MODEL
    except Exception as exc:
        if "out of memory" in str(exc).lower() or "cuda" in str(exc).lower():
            LOADED_MODEL = VoxCPM.from_pretrained(
                MODEL_ID,
                load_denoiser=False,
                local_files_only=True,
                optimize=False,
                device="cpu",
            )
            LOADED_DEVICE = "cpu"
            MODEL_STATE = "ready"
            return LOADED_MODEL
        MODEL_STATE = "error"
        MODEL_ERROR = str(exc)
        raise


def _ensure_background_download():
    global DOWNLOAD_THREAD, MODEL_STATE, MODEL_ERROR
    if DOWNLOAD_THREAD is not None and DOWNLOAD_THREAD.is_alive():
        return
    if _weights_cached_locally():
        return
    MODEL_STATE = "downloading"
    MODEL_ERROR = ""

    def _run():
        global MODEL_STATE, MODEL_ERROR
        try:
            from huggingface_hub import snapshot_download
            snapshot_download(repo_id=MODEL_ID)
            with MODEL_LOCK:
                _load_model_locked()
        except Exception as exc:
            MODEL_STATE = "error"
            MODEL_ERROR = str(exc)

    DOWNLOAD_THREAD = threading.Thread(target=_run, daemon=True)
    DOWNLOAD_THREAD.start()


def _get_model():
    if not _weights_cached_locally():
        _ensure_background_download()
        dl = _cached_bytes_mb()
        raise RuntimeError(
            f"DOWNLOADING:VoxCPM2 model weights are still downloading ({dl:.0f} / {TOTAL_MB:.0f} MB). "
            f"Wait for download completion in App Settings → Speech Engines, or select another enabled TTS engine."
        )
    with MODEL_LOCK:
        return _load_model_locked()


class VoxCpmHandler(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass

    def _send_json(self, code: int, payload: dict):
        raw = json.dumps(payload).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def do_GET(self):
        if self.path in ("/health", "/v1/health"):
            ready = LOADED_MODEL is not None or _weights_cached_locally()
            status = "ready" if ready else MODEL_STATE
            self._send_json(200, {
                "ok": True,
                "engine": "voxcpm2",
                "model": MODEL_ID,
                "loaded": LOADED_MODEL is not None,
                "device": LOADED_DEVICE,
                "weights_ready": ready,
                "status": status,
                "downloaded_mb": _cached_bytes_mb(),
                "total_mb": TOTAL_MB,
                "error": MODEL_ERROR,
            })
            return
        if self.path in ("/voices", "/v1/voices", "/v1/models"):
            self._send_json(200, {
                "voices": [
                    {"id": "default", "name": "VoxCPM2 Multilingual Neutral", "language": "multi"},
                    {"id": "expressive", "name": "VoxCPM2 Expressive", "language": "multi"},
                ]
            })
            return
        self._send_json(404, {"error": "Not found"})

    def do_POST(self):
        if self.path == "/shutdown":
            self._send_json(200, {"ok": True})
            threading.Thread(target=lambda: SERVER_REF.shutdown(), daemon=True).start()
            return
        if self.path == "/warmup":
            _ensure_background_download()
            self._send_json(200, {"ok": True, "status": MODEL_STATE})
            return
        if self.path not in ("/", "/v1/audio/speech", "/audio/speech", "/api/tts"):
            self._send_json(404, {"error": "Not found"})
            return
        try:
            clen = int(self.headers.get("Content-Length", "0"))
            raw = self.rfile.read(clen).decode("utf-8", errors="replace") if clen > 0 else "{}"
            body = json.loads(raw) if raw.strip().startswith("{") else {"text": raw}
            text = str(body.get("input") or body.get("text") or "").strip()
            if not text:
                self._send_json(400, {"error": "Field 'input' or 'text' is required."})
                return
            import numpy as np
            import soundfile as sf
            try:
                model = _get_model()
            except RuntimeError as rt_err:
                if str(rt_err).startswith("DOWNLOADING:"):
                    self._send_json(503, {"error": str(rt_err)[12:]})
                    return
                raise
            wav = model.generate(text=text)
            sr = getattr(model, "sample_rate", 16000)
            if hasattr(model, "tts_model") and hasattr(model.tts_model, "sample_rate"):
                sr = model.tts_model.sample_rate
            arr = np.asarray(wav, dtype=np.float32).squeeze()
            if arr.size == 0:
                self._send_json(500, {"error": "VoxCPM2 returned empty audio waveform."})
                return
            arr = np.clip(arr, -1.0, 1.0)
            pcm16 = (arr * 32767.0).astype(np.int16)
            buf = io.BytesIO()
            sf.write(buf, pcm16, int(sr), format="WAV", subtype="PCM_16")
            wav_bytes = buf.getvalue()
            self.send_response(200)
            self.send_header("Content-Type", "audio/wav")
            self.send_header("Content-Length", str(len(wav_bytes)))
            self.end_headers()
            self.wfile.write(wav_bytes)
        except Exception as exc:
            self._send_json(500, {"error": str(exc), "trace": traceback.format_exc(limit=3)})


def main():
    global SERVER_REF, MODEL_ID
    parser = argparse.ArgumentParser()
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=18432)
    parser.add_argument("--model", default="openbmb/VoxCPM2")
    args = parser.parse_args()
    MODEL_ID = args.model
    SERVER_REF = ThreadingHTTPServer((args.host, args.port), VoxCpmHandler)
    print(f"[antic-voxcpm2] Listening on http://{args.host}:{args.port}", flush=True)
    if not _weights_cached_locally():
        _ensure_background_download()
    try:
        SERVER_REF.serve_forever()
    finally:
        SERVER_REF.server_close()


if __name__ == "__main__":
    main()
''';

const String kAnticSeamlessM4tWorkerScript = r'''
import argparse
import io
import json
import os
import re
import tempfile
import threading
import traceback
from email.parser import BytesParser
from email.policy import default as email_default_policy
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

os.environ.setdefault("HF_HUB_DISABLE_PROGRESS_BARS", "1")
os.environ.setdefault("HF_HUB_DISABLE_XET", "1")
os.environ.setdefault("PYTHONIOENCODING", "utf-8")
os.environ.setdefault("PYTHONUTF8", "1")

MODEL_LOCK = threading.Lock()
LOADED_PROC = None
LOADED_MODEL = None
LOADED_DEVICE = "cpu"
MODEL_ID = "facebook/seamless-m4t-v2-large"
SERVER_REF = None
MODEL_STATE = "not_loaded"
MODEL_ERROR = ""
DOWNLOAD_THREAD = None
TOTAL_MB = 9200.0

LANG_TO_FLORES = {
    "en": "eng",
    "fr": "fra",
    "ar": "arb",
    "ar-ma": "ary",
    "ary": "ary",
    "ar-eg": "arz",
    "es": "spa",
    "de": "deu",
    "it": "ita",
    "pt": "por",
    "zh": "cmn",
    "ja": "jpn",
    "ko": "kor",
    "ru": "rus",
    "tr": "tur",
    "nl": "nld",
    "pl": "pol",
    "hi": "hin",
}


def _map_lang(code: str) -> str:
    low = (code or "en").strip().lower()
    if low in LANG_TO_FLORES:
        return LANG_TO_FLORES[low]
    short = low.split("-")[0]
    return LANG_TO_FLORES.get(short, "eng")


def _parse_multipart(content_type: str, body: bytes):
    raw_msg = f"Content-Type: {content_type}\r\nMIME-Version: 1.0\r\n\r\n".encode("utf-8") + body
    msg = BytesParser(policy=email_default_policy).parsebytes(raw_msg)
    fields = {}
    files = {}
    filenames = {}
    if msg.is_multipart():
        for part in msg.iter_parts():
            disp = part.get("Content-Disposition", "")
            m_name = re.search(r'name="([^"]+)"', disp)
            if not m_name:
                continue
            name = m_name.group(1)
            payload = part.get_payload(decode=True) or b""
            m_fn = re.search(r'filename="([^"]+)"', disp)
            if m_fn:
                files[name] = payload
                filenames[name] = m_fn.group(1)
            else:
                fields[name] = payload.decode("utf-8", errors="replace").strip()
    return fields, files, filenames


def _cache_dir_for(repo_id: str) -> str:
    hub = os.path.join(
        os.environ.get("HF_HOME", os.path.join(os.path.expanduser("~"), ".cache", "huggingface")),
        "hub",
    )
    return os.path.join(hub, "models--" + repo_id.replace("/", "--"))


def _cached_bytes_mb() -> float:
    blobs = os.path.join(_cache_dir_for(MODEL_ID), "blobs")
    if not os.path.isdir(blobs):
        return 0.0
    total = 0
    for fn in os.listdir(blobs):
        fp = os.path.join(blobs, fn)
        try:
            if os.path.isfile(fp):
                total += os.path.getsize(fp)
        except OSError:
            pass
    return round(total / (1024 * 1024), 1)


def _weights_cached_locally() -> bool:
    snaps = os.path.join(_cache_dir_for(MODEL_ID), "snapshots")
    if not os.path.isdir(snaps):
        return False
    for rev in os.listdir(snaps):
        rdir = os.path.join(snaps, rev)
        if not os.path.isdir(rdir):
            continue
        idx_path = os.path.join(rdir, "model.safetensors.index.json")
        if os.path.isfile(idx_path):
            try:
                with open(idx_path, "r", encoding="utf-8") as f:
                    idx = json.load(f)
                shards = set((idx.get("weight_map") or {}).values())
                if shards and all(
                    os.path.isfile(os.path.join(rdir, sh))
                    and os.path.getsize(os.path.join(rdir, sh)) > 50 * 1024 * 1024
                    for sh in shards
                ):
                    return True
                continue
            except Exception:
                continue
        for fn in os.listdir(rdir):
            if fn.endswith((".safetensors", ".bin")):
                fp = os.path.join(rdir, fn)
                if os.path.isfile(fp) and os.path.getsize(fp) > 100 * 1024 * 1024:
                    return True
    return False


def _load_model_locked():
    global LOADED_PROC, LOADED_MODEL, LOADED_DEVICE, MODEL_STATE, MODEL_ERROR
    if LOADED_MODEL is not None:
        MODEL_STATE = "ready"
        return LOADED_PROC, LOADED_MODEL, LOADED_DEVICE
    import torch
    from transformers import AutoProcessor, SeamlessM4Tv2Model

    MODEL_STATE = "loading"
    MODEL_ERROR = ""
    dev = "cpu"
    if torch.cuda.is_available():
        try:
            free_b, _ = torch.cuda.mem_get_info()
            if free_b / (1024 * 1024) >= 10000:
                dev = "cuda"
        except Exception:
            dev = "cpu"
    LOADED_PROC = AutoProcessor.from_pretrained(MODEL_ID, local_files_only=True)
    LOADED_MODEL = SeamlessM4Tv2Model.from_pretrained(MODEL_ID, local_files_only=True).to(dev)
    LOADED_DEVICE = dev
    MODEL_STATE = "ready"
    return LOADED_PROC, LOADED_MODEL, LOADED_DEVICE


def _ensure_background_download():
    global DOWNLOAD_THREAD, MODEL_STATE, MODEL_ERROR
    if DOWNLOAD_THREAD is not None and DOWNLOAD_THREAD.is_alive():
        return
    if _weights_cached_locally():
        return
    MODEL_STATE = "downloading"
    MODEL_ERROR = ""

    def _run():
        global MODEL_STATE, MODEL_ERROR
        try:
            from huggingface_hub import snapshot_download
            snapshot_download(repo_id=MODEL_ID)
            with MODEL_LOCK:
                _load_model_locked()
        except Exception as exc:
            MODEL_STATE = "error"
            MODEL_ERROR = str(exc)

    DOWNLOAD_THREAD = threading.Thread(target=_run, daemon=True)
    DOWNLOAD_THREAD.start()


def _get_model():
    if not _weights_cached_locally():
        _ensure_background_download()
        dl = _cached_bytes_mb()
        raise RuntimeError(
            f"DOWNLOADING:SeamlessM4T v2 model weights are still downloading ({dl:.0f} / {TOTAL_MB:.0f} MB). "
            f"Wait for download completion in App Settings → Speech Engines, or select another enabled engine."
        )
    with MODEL_LOCK:
        return _load_model_locked()


class SeamlessHandler(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass

    def _send_json(self, code: int, payload: dict):
        raw = json.dumps(payload).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def do_GET(self):
        if self.path in ("/health", "/v1/health"):
            ready = LOADED_MODEL is not None or _weights_cached_locally()
            status = "ready" if ready else MODEL_STATE
            self._send_json(200, {
                "ok": True,
                "engine": "seamless-m4t-v2",
                "model": MODEL_ID,
                "loaded": LOADED_MODEL is not None,
                "device": LOADED_DEVICE,
                "weights_ready": ready,
                "status": status,
                "downloaded_mb": _cached_bytes_mb(),
                "total_mb": TOTAL_MB,
                "error": MODEL_ERROR,
            })
            return
        if self.path in ("/voices", "/v1/voices", "/v1/models"):
            self._send_json(200, {
                "voices": [
                    {"id": "ary", "name": "SeamlessM4T Moroccan Darija (ary)", "language": "ar-MA"},
                    {"id": "arb", "name": "SeamlessM4T Arabic (arb)", "language": "ar-SA"},
                    {"id": "fra", "name": "SeamlessM4T French (fra)", "language": "fr-FR"},
                    {"id": "eng", "name": "SeamlessM4T English (eng)", "language": "en-US"},
                    {"id": "spa", "name": "SeamlessM4T Spanish (spa)", "language": "es-ES"},
                ]
            })
            return
        self._send_json(404, {"error": "Not found"})

    def do_POST(self):
        if self.path == "/shutdown":
            self._send_json(200, {"ok": True})
            threading.Thread(target=lambda: SERVER_REF.shutdown(), daemon=True).start()
            return
        if self.path == "/warmup":
            _ensure_background_download()
            self._send_json(200, {"ok": True, "status": MODEL_STATE})
            return
        if self.path in ("/v1/audio/transcriptions", "/audio/transcriptions", "/inference"):
            try:
                ctype = self.headers.get("Content-Type", "")
                clen = int(self.headers.get("Content-Length", "0"))
                raw_body = self.rfile.read(clen) if clen > 0 else b""
                audio_bytes = b""
                audio_ext = ".wav"
                tgt_lang = "eng"
                if "multipart/form-data" in ctype:
                    fields, files, filenames = _parse_multipart(ctype, raw_body)
                    audio_bytes = files.get("file", b"")
                    fn = filenames.get("file", "")
                    if fn and "." in fn:
                        ext = "." + fn.rsplit(".", 1)[-1].lower()
                        if re.match(r"^\.[a-z0-9]{2,5}$", ext):
                            audio_ext = ext
                    if fields.get("language"):
                        tgt_lang = _map_lang(str(fields["language"]))
                else:
                    audio_bytes = raw_body
                if not audio_bytes:
                    self._send_json(400, {"error": "No audio bytes provided."})
                    return
                try:
                    proc, model, dev = _get_model()
                except RuntimeError as rt_err:
                    if str(rt_err).startswith("DOWNLOADING:"):
                        self._send_json(503, {"error": str(rt_err)[12:]})
                        return
                    raise
                import soundfile as sf
                import numpy as np
                with tempfile.NamedTemporaryFile(suffix=audio_ext, delete=False) as tf:
                    tf.write(audio_bytes)
                    tmp_path = tf.name
                try:
                    audio, sr = sf.read(tmp_path)
                    if audio.ndim > 1:
                        audio = np.mean(audio, axis=1)
                    inputs = proc(audios=audio, sampling_rate=sr, return_tensors="pt").to(dev)
                    out_tokens = model.generate(**inputs, tgt_lang=tgt_lang, generate_speech=False)
                    text = proc.decode(out_tokens[0].tolist()[0], skip_special_tokens=True)
                    self._send_json(200, {
                        "text": text.strip(),
                        "language": tgt_lang,
                        "model": MODEL_ID,
                        "device": dev,
                    })
                finally:
                    try:
                        os.unlink(tmp_path)
                    except OSError:
                        pass
            except Exception as exc:
                self._send_json(500, {"error": str(exc), "trace": traceback.format_exc(limit=3)})
            return

        if self.path in ("/", "/v1/audio/speech", "/audio/speech", "/api/tts"):
            try:
                clen = int(self.headers.get("Content-Length", "0"))
                raw = self.rfile.read(clen).decode("utf-8", errors="replace") if clen > 0 else "{}"
                body = json.loads(raw) if raw.strip().startswith("{") else {"text": raw}
                text = str(body.get("input") or body.get("text") or "").strip()
                voice_lang = str(body.get("voice") or body.get("language") or "en").strip()
                if not text:
                    self._send_json(400, {"error": "Field 'input' or 'text' is required."})
                    return
                import numpy as np
                import soundfile as sf
                try:
                    proc, model, dev = _get_model()
                except RuntimeError as rt_err:
                    if str(rt_err).startswith("DOWNLOADING:"):
                        self._send_json(503, {"error": str(rt_err)[12:]})
                        return
                    raise
                tgt = _map_lang(voice_lang)
                inputs = proc(text=text, src_lang=tgt, return_tensors="pt").to(dev)
                audio_arr = model.generate(**inputs, tgt_lang=tgt)[0].cpu().numpy().squeeze()
                sr = getattr(model.config, "sampling_rate", 16000)
                arr = np.asarray(audio_arr, dtype=np.float32).squeeze()
                arr = np.clip(arr, -1.0, 1.0)
                pcm16 = (arr * 32767.0).astype(np.int16)
                buf = io.BytesIO()
                sf.write(buf, pcm16, int(sr), format="WAV", subtype="PCM_16")
                wav_bytes = buf.getvalue()
                self.send_response(200)
                self.send_header("Content-Type", "audio/wav")
                self.send_header("Content-Length", str(len(wav_bytes)))
                self.end_headers()
                self.wfile.write(wav_bytes)
            except Exception as exc:
                self._send_json(500, {"error": str(exc), "trace": traceback.format_exc(limit=3)})
            return

        self._send_json(404, {"error": "Not found"})


def main():
    global SERVER_REF, MODEL_ID
    parser = argparse.ArgumentParser()
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=18433)
    parser.add_argument("--model", default="facebook/seamless-m4t-v2-large")
    args = parser.parse_args()
    MODEL_ID = args.model
    SERVER_REF = ThreadingHTTPServer((args.host, args.port), SeamlessHandler)
    print(f"[antic-seamless-m4t-v2] Listening on http://{args.host}:{args.port}", flush=True)
    if not _weights_cached_locally():
        _ensure_background_download()
    try:
        SERVER_REF.serve_forever()
    finally:
        SERVER_REF.server_close()


if __name__ == "__main__":
    main()
''';

const String kAnticPiperWorkerScript = r'''
import argparse
import io
import json
import os
import threading
import traceback
import urllib.request
import wave
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

os.environ.setdefault("PYTHONIOENCODING", "utf-8")
os.environ.setdefault("PYTHONUTF8", "1")

from piper.voice import PiperVoice

VOICE_LOCK = threading.Lock()
LOADED_VOICES = {}
VOICES_DIR = ""
SERVER_REF = None

MULTILINGUAL_CATALOG = {
    "en": ("en_US-lessac-medium", "en/en_US/lessac/medium/en_US-lessac-medium"),
    "fr": ("fr_FR-siwis-medium", "fr/fr_FR/siwis/medium/fr_FR-siwis-medium"),
    "ar": ("ar_JO-kareem-medium", "ar/ar_JO/kareem/medium/ar_JO-kareem-medium"),
    "es": ("es_ES-davefx-medium", "es/es_ES/davefx/medium/es_ES-davefx-medium"),
    "de": ("de_DE-thorsten-medium", "de/de_DE/thorsten/medium/de_DE-thorsten-medium"),
    "it": ("it_IT-paola-medium", "it/it_IT/paola/medium/it_IT-paola-medium"),
    "pt": ("pt_BR-faber-medium", "pt/pt_BR/faber/medium/pt_BR-faber-medium"),
    "ru": ("ru_RU-dmitri-medium", "ru/ru_RU/dmitri/medium/ru_RU-dmitri-medium"),
    "zh": ("zh_CN-huayan-medium", "zh/zh_CN/huayan/medium/zh_CN-huayan-medium"),
    "tr": ("tr_TR-dfki-medium", "tr/tr_TR/dfki/medium/tr_TR-dfki-medium"),
    "nl": ("nl_NL-mls-medium", "nl/nl_NL/mls/medium/nl_NL-mls-medium"),
    "pl": ("pl_PL-gosia-medium", "pl/pl_PL/gosia/medium/pl_PL-gosia-medium"),
}


def _detect_lang_code(text: str) -> str:
    for ch in text:
        o = ord(ch)
        if 0x0600 <= o <= 0x06FF:
            return "ar"
        if 0x4E00 <= o <= 0x9FFF:
            return "zh"
        if 0x0400 <= o <= 0x04FF:
            return "ru"
    low = text.lower()
    if any(w in low for w in ("bonjour", "merci", "avec", "pour", "vous", "est-ce", "c'est")):
        return "fr"
    if any(w in low for w in ("hola", "gracias", "buenos", "cómo", "para")):
        return "es"
    if any(w in low for w in ("hallo", "danke", "nicht", "und", "bitte")):
        return "de"
    return "en"


def _ensure_voice_for_lang(lang_code: str):
    entry = MULTILINGUAL_CATALOG.get(lang_code)
    if not entry or not VOICES_DIR:
        return None
    vid, rel = entry
    onnx_path = os.path.join(VOICES_DIR, f"{vid}.onnx")
    json_path = os.path.join(VOICES_DIR, f"{vid}.onnx.json")
    if os.path.isfile(onnx_path) and os.path.isfile(json_path):
        return onnx_path
    base_url = "https://huggingface.co/rhasspy/piper-voices/resolve/v1.0.0/"
    try:
        os.makedirs(VOICES_DIR, exist_ok=True)
        for ext, dst in ((".onnx", onnx_path), (".onnx.json", json_path)):
            if not os.path.isfile(dst):
                urllib.request.urlretrieve(base_url + rel + ext, dst + ".part")
                os.replace(dst + ".part", dst)
        return onnx_path
    except Exception:
        return None


def _discover_voices():
    voices = []
    if not VOICES_DIR or not os.path.isdir(VOICES_DIR):
        return voices
    for name in sorted(os.listdir(VOICES_DIR)):
        if name.endswith(".onnx"):
            vid = name[:-5]
            voices.append({
                "id": vid,
                "name": vid.replace("_", " ").replace("-", " "),
                "language": vid.split("-")[0].replace("_", "-") if "-" in vid else "en-US",
                "path": os.path.join(VOICES_DIR, name),
            })
    return voices


def _load_voice(voice_id: str, text: str = ""):
    voices = _discover_voices()
    req = (voice_id or "").strip().lower()
    chosen = None
    if req and req != "auto":
        for v in voices:
            if v["id"].lower() == req or req in v["id"].lower():
                chosen = v
                break
        if chosen is None and len(req) >= 2:
            dl = _ensure_voice_for_lang(req[:2])
            if dl:
                voices = _discover_voices()
                for v in voices:
                    if v["path"] == dl:
                        chosen = v
                        break
    if chosen is None:
        lang = _detect_lang_code(text)
        for v in voices:
            if v["language"].lower().startswith(lang):
                chosen = v
                break
        if chosen is None:
            dl = _ensure_voice_for_lang(lang)
            if dl:
                voices = _discover_voices()
                for v in voices:
                    if v["path"] == dl:
                        chosen = v
                        break
    if chosen is None:
        if not voices:
            raise RuntimeError("No Piper ONNX voice models installed in voices directory.")
        chosen = voices[0]
    with VOICE_LOCK:
        cached = LOADED_VOICES.get(chosen["id"])
        if cached is not None:
            return cached
        voice = PiperVoice.load(chosen["path"])
        LOADED_VOICES[chosen["id"]] = voice
        return voice


class PiperHandler(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass

    def _send_json(self, code: int, payload: dict):
        raw = json.dumps(payload).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def do_GET(self):
        if self.path in ("/health", "/api/health"):
            voices = _discover_voices()
            self._send_json(200, {
                "ok": True,
                "engine": "piper-tts",
                "voices_count": len(voices),
                "voices": [v["id"] for v in voices],
            })
            return
        if self.path in ("/voices", "/api/voices"):
            self._send_json(200, {
                "voices": [
                    {"id": v["id"], "name": v["name"], "language": v["language"]}
                    for v in _discover_voices()
                ]
            })
            return
        self._send_json(404, {"error": "Not found"})

    def do_POST(self):
        if self.path == "/shutdown":
            self._send_json(200, {"ok": True})
            threading.Thread(target=lambda: SERVER_REF.shutdown(), daemon=True).start()
            return
        if self.path not in ("/", "/api/tts", "/tts", "/v1/audio/speech"):
            self._send_json(404, {"error": "Not found"})
            return
        try:
            clen = int(self.headers.get("Content-Length", "0"))
            raw = self.rfile.read(clen).decode("utf-8", errors="replace") if clen > 0 else "{}"
            body = json.loads(raw) if raw.strip().startswith("{") else {"text": raw}
            text = str(body.get("text") or body.get("input") or "").strip()
            voice_id = str(body.get("voice") or "").strip()
            if not text:
                self._send_json(400, {"error": "Field 'text' is required."})
                return
            voice = _load_voice(voice_id, text)
            buf = io.BytesIO()
            with wave.open(buf, "wb") as wf:
                if hasattr(voice, "synthesize_wav"):
                    voice.synthesize_wav(text, wf)
                else:
                    voice.synthesize(text, wf)
            wav_bytes = buf.getvalue()
            self.send_response(200)
            self.send_header("Content-Type", "audio/wav")
            self.send_header("Content-Length", str(len(wav_bytes)))
            self.end_headers()
            self.wfile.write(wav_bytes)
        except Exception as exc:
            self._send_json(500, {
                "error": str(exc),
                "trace": traceback.format_exc(limit=3),
            })


def main():
    global SERVER_REF, VOICES_DIR
    parser = argparse.ArgumentParser()
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=18431)
    parser.add_argument("--voices-dir", required=True)
    args = parser.parse_args()
    VOICES_DIR = args.voices_dir
    SERVER_REF = ThreadingHTTPServer((args.host, args.port), PiperHandler)
    print(f"[antic-piper] Listening on http://{args.host}:{args.port}", flush=True)
    try:
        SERVER_REF.serve_forever()
    finally:
        SERVER_REF.server_close()


if __name__ == "__main__":
    main()
''';
