/// First-party ANTIC local Python Diffusers inference worker script.
///
/// Written into `<runtimeRoot>/worker/antic_diffusers_worker.py` and executed
/// strictly inside ANTIC's isolated managed Python environment.
///
/// Security guarantees:
/// - Loopback-only (`127.0.0.1`), never exposed to LAN.
/// - `trust_remote_code=False` enforced on all pipeline loads.
/// - Writes generated media directly to the requested workspace media directory.
const String kAnticDiffusersWorkerScript = r'''
import argparse
import base64
import gc
import inspect
import io
import json
import os
import sys
import threading
import time
import traceback
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

# Prevent tqdm / diffusers / Windows pipe writes from raising [Errno 22] Invalid argument.
os.environ.setdefault("TQDM_DISABLE", "1")
os.environ.setdefault("HF_HUB_DISABLE_PROGRESS_BARS", "1")
os.environ.setdefault("PYTHONIOENCODING", "utf-8")
os.environ.setdefault("PYTHONUTF8", "1")


class _SafeStream(io.TextIOBase):
    def __init__(self, inner):
        self._inner = inner

    def write(self, s):
        if self._inner is None:
            return len(s)
        try:
            return self._inner.write(s)
        except Exception:
            try:
                safe = s.encode("ascii", errors="replace").decode("ascii")
                return self._inner.write(safe)
            except Exception:
                return len(s)

    def flush(self):
        if self._inner is None:
            return
        try:
            self._inner.flush()
        except Exception:
            pass

    def isatty(self):
        return False


sys.stdout = _SafeStream(sys.stdout)
sys.stderr = _SafeStream(sys.stderr)

import torch
from PIL import Image
from diffusers import AutoPipelineForText2Image, AutoPipelineForImage2Image, DiffusionPipeline
try:
    from diffusers.utils import logging as _diffusers_logging
    _diffusers_logging.disable_progress_bar()
except Exception:
    pass

STATE_LOCK = threading.Lock()
LOADED_PIPELINE = None
LOADED_MODEL_PATH = ""
LOADED_TASK = "text_to_image"
LOADED_DEVICE = "cpu"
LOADED_DTYPE = torch.float32
JOBS = {}
SERVER_REF = None
API_KEY = ""


def _dir_size_bytes(path: str) -> int:
    total = 0
    try:
        if os.path.isfile(path):
            return os.path.getsize(path)
        for root, _, files in os.walk(path):
            for name in files:
                if name.endswith((".safetensors", ".bin", ".pt", ".pth", ".ckpt")):
                    try:
                        total += os.path.getsize(os.path.join(root, name))
                    except OSError:
                        pass
    except Exception:
        pass
    return total


def _filter_pipeline_kwargs(pipe, kwargs: dict) -> dict:
    """Passe-partout kwarg adapter: inspects pipe.__call__ signature and drops
    any argument the loaded architecture does not accept (e.g. guidance_scale,
    negative_prompt, callback_on_step_end, num_images_per_prompt)."""
    try:
        sig = inspect.signature(pipe.__call__)
        params = sig.parameters
        if any(p.kind == inspect.Parameter.VAR_KEYWORD for p in params.values()):
            return kwargs
        return {k: v for k, v in kwargs.items() if k in params}
    except Exception:
        return kwargs


def _snap_dim(v: int, multiple: int = 16, minimum: int = 64) -> int:
    return max(minimum, int(round(v / float(multiple))) * multiple)


def _select_device_and_dtype(model_size_bytes: int = 0):
    if torch.cuda.is_available():
        dtype = torch.bfloat16 if torch.cuda.is_bf16_supported() else torch.float16
        return "cuda", dtype
    if hasattr(torch.backends, "mps") and torch.backends.mps.is_available():
        return "mps", torch.float16
    # On CPU, loading large models (>2.5 GB weights) in float32 doubles RAM
    # usage and triggers DefaultCPUAllocator OOM on 16 GB laptops. Use bfloat16
    # to cut RAM usage in half.
    if model_size_bytes > 2_500_000_000:
        return "cpu", torch.bfloat16
    return "cpu", torch.float32


def _build_auto_quant_config(model_path: str, model_bytes: int, device: str, dtype):
    """Automatically enables 4-bit NF4 quantization (via bitsandbytes) on CUDA
    when a model's weights exceed comfortable host VRAM/RAM limits (e.g.
    Z-Image-Turbo 30 GB on a 16 GB RAM / 4 GB VRAM laptop). Leaves smaller
    models untouched at native BF16/FP16."""
    if device != "cuda" or model_bytes < 10_000_000_000:
        return None
    try:
        total_vram_gb = torch.cuda.get_device_properties(0).total_memory / (1024 ** 3)
        model_gb = model_bytes / (1024 ** 3)
        # Skip quantization if GPU VRAM can comfortably hold the model natively.
        if total_vram_gb >= model_gb * 1.15:
            return None
        import bitsandbytes  # noqa: F401
        from diffusers import PipelineQuantizationConfig
    except Exception:
        return None

    # Inspect model_index.json dynamically to quantize only heavy neural
    # components (transformer / unet / text_encoder*), never VAE or tokenizers.
    components = []
    if os.path.isdir(model_path):
        idx_path = os.path.join(model_path, "model_index.json")
        if os.path.isfile(idx_path):
            try:
                with open(idx_path, "r", encoding="utf-8") as f:
                    idx = json.load(f)
                for key in idx.keys():
                    if key in ("transformer", "unet", "text_encoder", "text_encoder_2", "text_encoder_3"):
                        components.append(key)
            except Exception:
                pass
    if not components:
        components = ["transformer", "text_encoder"]

    try:
        return PipelineQuantizationConfig(
            quant_backend="bitsandbytes_4bit",
            quant_kwargs={
                "load_in_4bit": True,
                "bnb_4bit_quant_type": "nf4",
                "bnb_4bit_use_double_quant": True,
                "bnb_4bit_compute_dtype": dtype,
            },
            components_to_quantize=components,
        )
    except Exception:
        return None


def _load_pipeline(model_path: str, task: str = "text_to_image", cpu_offload: bool = False):
    global LOADED_PIPELINE, LOADED_MODEL_PATH, LOADED_TASK, LOADED_DEVICE, LOADED_DTYPE
    with STATE_LOCK:
        if LOADED_PIPELINE is not None and LOADED_MODEL_PATH == model_path and LOADED_TASK == task:
            return {"loaded": True, "reused": True, "device": LOADED_DEVICE}

        if LOADED_PIPELINE is not None:
            del LOADED_PIPELINE
            LOADED_PIPELINE = None
            gc.collect()
            if torch.cuda.is_available():
                torch.cuda.empty_cache()

        model_bytes = _dir_size_bytes(model_path) if os.path.exists(model_path) else 0
        device, dtype = _select_device_and_dtype(model_bytes)
        is_video_task = task in ("text_to_video", "image_to_video")
        cls = (
            DiffusionPipeline
            if is_video_task
            else (AutoPipelineForImage2Image if task in ("image_to_image", "image_editing") else AutoPipelineForText2Image)
        )
        local_only = os.path.isdir(model_path)
        quant_cfg = _build_auto_quant_config(model_path, model_bytes, device, dtype)
        load_kwargs = {
            "torch_dtype": dtype,
            "local_files_only": local_only,
            "low_cpu_mem_usage": True,
        }
        if quant_cfg is not None:
            load_kwargs["quantization_config"] = quant_cfg

        def _try_from_pretrained(kw):
            try:
                return cls.from_pretrained(model_path, trust_remote_code=False, **kw)
            except Exception as auto_err:
                # Newer Diffusers architectures (e.g. Flux2KleinPipeline,
                # ZImagePipeline, WanPipeline) may not be registered in
                # AutoPipeline mappings — fall back to DiffusionPipeline which
                # instantiates the exact `_class_name` from model_index.json.
                err_lower = str(auto_err).lower()
                if "autopipeline" in err_lower or "can't find a pipeline" in err_lower or "not supported" in err_lower:
                    return DiffusionPipeline.from_pretrained(model_path, trust_remote_code=False, **kw)
                raise

        try:
            try:
                pipe = _try_from_pretrained(load_kwargs)
            except Exception as quant_err:
                # If a pipeline does not accept quantization_config or bitsandbytes
                # fails due to missing Linux-only 'triton' on Windows, retry without
                # quantization so sequential CPU offload can still run.
                q_msg = str(quant_err).lower()
                if "quantization_config" in load_kwargs and (
                    isinstance(quant_err, (TypeError, ImportError, ModuleNotFoundError))
                    or "quantization_config" in q_msg
                    or "triton" in q_msg
                    or "bitsandbytes" in q_msg
                ):
                    fallback_kw = {k: v for k, v in load_kwargs.items() if k != "quantization_config"}
                    pipe = _try_from_pretrained(fallback_kw)
                    quant_cfg = None
                else:
                    raise
        except Exception as load_err:
            msg = str(load_err)
            if "DefaultCPUAllocator: not enough memory" in msg or isinstance(load_err, MemoryError):
                gb = model_bytes / (1024 ** 3) if model_bytes > 0 else 0
                size_hint = f" (~{gb:.1f} GB weights)" if gb > 0 else ""
                raise RuntimeError(
                    f"Not enough available system RAM to load this model{size_hint}. "
                    f"Close other memory-heavy apps (or unload Ollama models) to free RAM, "
                    f"or use a smaller model."
                ) from load_err
            raise

        if device == "cuda":
            total_vram_gb = 0.0
            try:
                total_vram_gb = torch.cuda.get_device_properties(0).total_memory / (1024 ** 3)
            except Exception:
                pass
            if quant_cfg is not None:
                # 4-bit bitsandbytes components are already placed via accelerate
                # and do not support `.to(device)` or sequential offload; use
                # model-level CPU offload when available.
                if hasattr(pipe, "enable_model_cpu_offload"):
                    pipe.enable_model_cpu_offload()
            elif total_vram_gb > 0 and total_vram_gb <= 6.5 and hasattr(pipe, "enable_sequential_cpu_offload"):
                pipe.enable_sequential_cpu_offload()
            elif (cpu_offload or (total_vram_gb > 0 and total_vram_gb <= 10.5)) and hasattr(pipe, "enable_model_cpu_offload"):
                pipe.enable_model_cpu_offload()
            else:
                pipe = pipe.to(device)
        else:
            pipe = pipe.to(device)

        if hasattr(pipe, "enable_attention_slicing"):
            try:
                pipe.enable_attention_slicing()
            except Exception:
                pass
        if hasattr(pipe, "vae") and hasattr(pipe.vae, "enable_slicing"):
            try:
                pipe.vae.enable_slicing()
            except Exception:
                pass

        # Ensure pipelines that call tokenizer.apply_chat_template (e.g.
        # Flux2KleinPipeline, ZImagePipeline with Qwen3 text encoders) always
        # have a valid chat_template even if chat_template.jinja was omitted.
        _default_chat_tpl = (
            "{% for message in messages %}"
            "<|im_start|>{{ message['role'] }}\n{{ message['content'] }}<|im_end|>\n"
            "{% endfor %}"
            "{% if add_generation_prompt %}<|im_start|>assistant\n{% endif %}"
        )
        for _tok_attr in ("tokenizer", "tokenizer_2", "tokenizer_3"):
            _tok = getattr(pipe, _tok_attr, None)
            if _tok is not None and getattr(_tok, "chat_template", None) is None:
                _loaded_tpl = None
                if os.path.isdir(model_path):
                    for _cand in (
                        os.path.join(model_path, _tok_attr, "chat_template.jinja"),
                        os.path.join(model_path, "chat_template.jinja"),
                    ):
                        if os.path.isfile(_cand):
                            try:
                                with open(_cand, "r", encoding="utf-8") as _tf:
                                    _loaded_tpl = _tf.read()
                                break
                            except Exception:
                                pass
                _tok.chat_template = _loaded_tpl or _default_chat_tpl

        LOADED_PIPELINE = pipe
        LOADED_MODEL_PATH = model_path
        LOADED_TASK = task
        LOADED_DEVICE = device
        LOADED_DTYPE = dtype
        return {"loaded": True, "reused": False, "device": device}


def _run_generation_job(job_id: str, req: dict):
    job = JOBS[job_id]
    try:
        job["stage"] = "Loading model pipeline..."
        job["progress"] = 0.08
        model_path = req["model_path"]
        task = req.get("task", "text_to_image")
        cpu_offload = bool(req.get("cpu_offload", False))
        _load_pipeline(model_path, task=task, cpu_offload=cpu_offload)

        steps = max(1, int(req.get("steps", 20)))
        width = max(64, int(req.get("width", 512)))
        height = max(64, int(req.get("height", 512)))
        guidance = float(req.get("guidance_scale", 7.0))
        batch_size = max(1, min(4, int(req.get("batch_size", 1))))
        prompt = str(req.get("prompt", ""))
        neg_prompt = str(req.get("negative_prompt", "") or "")
        seed = req.get("seed")
        output_dir = req.get("output_dir") or ""
        if output_dir:
            os.makedirs(output_dir, exist_ok=True)
        elif not req.get("return_base64", False):
            output_dir = os.path.join(os.path.expanduser("~"), ".antic_media")
            os.makedirs(output_dir, exist_ok=True)

        generator = None
        if seed is not None:
            gen_dev = "cpu" if LOADED_DEVICE == "mps" else LOADED_DEVICE
            generator = torch.Generator(device=gen_dev).manual_seed(int(seed))

        def _step_cb(pipe, step_idx, timestep, cb_kwargs):
            if job.get("cancel_requested"):
                pipe._interrupt = True
                raise InterruptedError("Generation cancelled by user.")
            frac = 0.15 + (0.78 * ((step_idx + 1) / max(1, steps)))
            job["step"] = step_idx + 1
            job["total_steps"] = steps
            job["progress"] = min(0.93, frac)
            job["stage"] = f"Sampling step {step_idx + 1}/{steps}..."
            return cb_kwargs

        is_video_task = task in ("text_to_video", "image_to_video")
        fps = max(1, int(req.get("fps", 8)))
        num_frames = max(4, int(req.get("num_frames", fps * max(1, int(req.get("duration_seconds", 3))))))

        kwargs = {
            "prompt": prompt,
            "num_inference_steps": steps,
            "guidance_scale": guidance,
            "callback_on_step_end": _step_cb,
        }
        if is_video_task:
            kwargs["num_frames"] = num_frames
        else:
            kwargs["num_images_per_prompt"] = batch_size
        if generator is not None:
            kwargs["generator"] = generator
        if neg_prompt and req.get("supports_negative_prompt", True):
            kwargs["negative_prompt"] = neg_prompt

        ref_used = False
        orig_w = 0
        orig_h = 0
        orig_fmt = ""
        out_w = width
        out_h = height
        strength = float(req.get("denoise_strength", 0.65))

        if task in ("image_to_image", "image_editing", "image_to_video"):
            in_path = req.get("input_image_path")
            if isinstance(in_path, str) and in_path.startswith("data:") and "," in in_path:
                raw_bytes = base64.b64decode(in_path.split(",", 1)[1])
                raw_img = Image.open(io.BytesIO(raw_bytes))
            elif in_path and os.path.isfile(in_path):
                raw_img = Image.open(in_path)
            else:
                raise ValueError("Input image is required for image-to-image/editing.")
            orig_fmt = str(raw_img.format or "").upper()
            orig_w, orig_h = raw_img.size
            target_w = _snap_dim(width, 16)
            target_h = _snap_dim(height, 16)
            # Check if the loaded pipeline accepts explicit output width/height
            # alongside a reference image (e.g. Flux2KleinPipeline). If so, keep
            # the reference image in its natural aspect ratio (capped to max_side)
            # and pass target_w/target_h for the output aspect ratio. Otherwise,
            # center-crop+resize the init image to target_w x target_h (no stretching).
            accepts_wh = False
            try:
                _params = inspect.signature(LOADED_PIPELINE.__call__).parameters
                accepts_wh = "width" in _params and "height" in _params
            except Exception:
                accepts_wh = False

            rgb_img = raw_img.convert("RGB")
            if accepts_wh:
                max_side = max(target_w, target_h)
                scale = min(1.0, max_side / float(max(orig_w, orig_h)))
                ref_w = _snap_dim(int(round(orig_w * scale)), 16)
                ref_h = _snap_dim(int(round(orig_h * scale)), 16)
                init_img = rgb_img.resize((ref_w, ref_h), Image.LANCZOS)
                kwargs["width"] = target_w
                kwargs["height"] = target_h
            else:
                # Center-crop to requested aspect ratio without distorting subject.
                target_ar = target_w / float(target_h)
                orig_ar = orig_w / float(orig_h)
                if orig_ar > target_ar:
                    crop_w = int(round(orig_h * target_ar))
                    left = max(0, (orig_w - crop_w) // 2)
                    cropped = rgb_img.crop((left, 0, left + crop_w, orig_h))
                else:
                    crop_h = int(round(orig_w / target_ar))
                    top = max(0, (orig_h - crop_h) // 2)
                    cropped = rgb_img.crop((0, top, orig_w, top + crop_h))
                init_img = cropped.resize((target_w, target_h), Image.LANCZOS)

            out_w = target_w
            out_h = target_h
            kwargs["image"] = init_img
            kwargs["strength"] = max(0.05, min(0.98, strength))
            ref_used = True
        else:
            out_w = _snap_dim(width, 16)
            out_h = _snap_dim(height, 16)
            kwargs["width"] = out_w
            kwargs["height"] = out_h

        job["stage"] = (
            "Rendering video frames..."
            if is_video_task
            else ("Refining reference image..." if ref_used else "Generating image...")
        )
        job["progress"] = 0.15
        with STATE_LOCK:
            call_kwargs = _filter_pipeline_kwargs(LOADED_PIPELINE, kwargs)
            result = LOADED_PIPELINE(**call_kwargs)
            pipe_cls = type(LOADED_PIPELINE).__name__

        job["stage"] = "Encoding video..." if is_video_task else "Saving output to workspace..."
        job["progress"] = 0.95
        saved = []
        saved_b64 = []
        return_b64 = bool(req.get("return_base64", False))
        ts = int(time.time() * 1000)
        if is_video_task:
            from diffusers.utils import export_to_video
            frames_attr = getattr(result, "frames", None)
            if frames_attr is not None and len(frames_attr) > 0:
                video_frames = frames_attr[0]
            else:
                video_frames = getattr(result, "images", [])
            if not video_frames:
                raise RuntimeError("Video pipeline returned no frames.")
            fname = f"antic_{ts}_0.mp4"
            target_dir = output_dir or os.path.join(os.path.expanduser("~"), ".antic_media")
            os.makedirs(target_dir, exist_ok=True)
            out_path = os.path.join(target_dir, fname)
            export_to_video(video_frames, out_path, fps=fps)
            if return_b64:
                with open(out_path, "rb") as vf:
                    saved_b64.append(base64.b64encode(vf.read()).decode("ascii"))
                try:
                    os.unlink(out_path)
                except OSError:
                    pass
            else:
                saved.append(out_path)
        else:
            for idx, img in enumerate(result.images):
                if return_b64:
                    buf = io.BytesIO()
                    img.save(buf, format="PNG")
                    saved_b64.append(base64.b64encode(buf.getvalue()).decode("ascii"))
                else:
                    fname = f"antic_{ts}_{idx}.png"
                    out_path = os.path.join(output_dir, fname)
                    img.save(out_path, format="PNG")
                    saved.append(out_path)

        job["output_paths"] = saved
        if return_b64:
            job["output_videos_b64" if is_video_task else "output_images_b64"] = saved_b64
        job["diagnostics"] = {
            "operation": task,
            "reference_image_used": ref_used,
            "input_image_path": in_path if ref_used else "",
            "input_image_format": orig_fmt if ref_used else "",
            "input_image_dimensions": f"{orig_w}x{orig_h}" if ref_used else "",
            "output_image_dimensions": f"{out_w}x{out_h}",
            "pipeline_class": pipe_cls,
            "denoise_strength": kwargs.get("strength") if ref_used else None,
            "fps": fps if is_video_task else None,
            "num_frames": num_frames if is_video_task else None,
        }
        job["progress"] = 1.0
        job["stage"] = "Completed"
        job["status"] = "completed"
    except InterruptedError:
        job["status"] = "cancelled"
        job["stage"] = "Cancelled"
        job["error"] = "Generation cancelled."
    except Exception as exc:
        job["status"] = "failed"
        job["stage"] = "Failed"
        job["error"] = f"{exc}\n{traceback.format_exc(limit=4)}"


class AnticWorkerHandler(BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        try:
            if sys.stdout is not None:
                sys.stdout.write("[antic-worker] " + (format % args) + "\n")
                sys.stdout.flush()
        except Exception:
            pass

    def _send_json(self, code: int, payload: dict):
        raw = json.dumps(payload).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def _read_json(self) -> dict:
        length = int(self.headers.get("Content-Length", "0"))
        if length <= 0:
            return {}
        raw = self.rfile.read(length).decode("utf-8", errors="replace")
        return json.loads(raw)

    def _check_auth(self) -> bool:
        if not API_KEY:
            return True
        auth = self.headers.get("Authorization", "")
        if auth == f"Bearer {API_KEY}":
            return True
        self._send_json(401, {"ok": False, "error": "Unauthorized: invalid API key"})
        return False

    def do_GET(self):
        if not self._check_auth():
            return
        if self.path == "/health":
            import diffusers
            dev, _ = _select_device_and_dtype()
            self._send_json(200, {
                "ok": True,
                "status": "healthy",
                "torch_version": torch.__version__,
                "diffusers_version": diffusers.__version__,
                "device": dev,
                "cuda_available": bool(torch.cuda.is_available()),
                "loaded_model": LOADED_MODEL_PATH,
            })
            return

        if self.path.startswith("/jobs/"):
            job_id = self.path[len("/jobs/"):].split("/")[0]
            job = JOBS.get(job_id)
            if not job:
                self._send_json(404, {"error": f"Unknown job {job_id}"})
                return
            self._send_json(200, job)
            return

        self._send_json(404, {"error": "Not found"})

    def do_POST(self):
        if not self._check_auth():
            return
        try:
            body = self._read_json()
        except Exception as exc:
            self._send_json(400, {"error": f"Invalid JSON: {exc}"})
            return

        if self.path == "/load":
            try:
                info = _load_pipeline(
                    body["model_path"],
                    task=body.get("task", "text_to_image"),
                    cpu_offload=bool(body.get("cpu_offload", False)),
                )
                self._send_json(200, {"ok": True, **info})
            except Exception as exc:
                self._send_json(500, {"ok": False, "error": str(exc)})
            return

        if self.path == "/health-inference":
            try:
                model_path = body.get("model_path") or LOADED_MODEL_PATH
                if not model_path:
                    raise ValueError("model_path is required")
                _load_pipeline(model_path, cpu_offload=bool(body.get("cpu_offload", False)))
                with STATE_LOCK:
                    health_kwargs = _filter_pipeline_kwargs(
                        LOADED_PIPELINE,
                        {
                            "prompt": "health check",
                            "num_inference_steps": 1,
                            "width": 256,
                            "height": 256,
                            "guidance_scale": 0.0,
                        },
                    )
                    _ = LOADED_PIPELINE(**health_kwargs)
                self._send_json(200, {"ok": True, "device": LOADED_DEVICE})
            except Exception as exc:
                self._send_json(500, {"ok": False, "error": str(exc)})
            return

        if self.path == "/generate":
            job_id = str(uuid.uuid4())
            JOBS[job_id] = {
                "job_id": job_id,
                "status": "running",
                "stage": "Queued...",
                "progress": 0.02,
                "step": 0,
                "total_steps": int(body.get("steps", 20)),
                "output_paths": [],
                "error": None,
                "cancel_requested": False,
            }
            t = threading.Thread(target=_run_generation_job, args=(job_id, body), daemon=True)
            t.start()
            self._send_json(200, {"ok": True, "job_id": job_id})
            return

        if self.path.startswith("/jobs/") and self.path.endswith("/cancel"):
            job_id = self.path[len("/jobs/"):-len("/cancel")]
            job = JOBS.get(job_id)
            if job:
                job["cancel_requested"] = True
                self._send_json(200, {"ok": True, "cancelled": True})
            else:
                self._send_json(404, {"error": f"Unknown job {job_id}"})
            return

        if self.path == "/shutdown":
            self._send_json(200, {"ok": True})
            threading.Thread(target=lambda: SERVER_REF.shutdown(), daemon=True).start()
            return

        self._send_json(404, {"error": "Not found"})


def main():
    global SERVER_REF, API_KEY
    parser = argparse.ArgumentParser()
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=18420)
    parser.add_argument("--api-key", default=os.environ.get("ANTIC_WORKER_API_KEY", ""))
    args = parser.parse_args()
    API_KEY = args.api_key or ""
    SERVER_REF = ThreadingHTTPServer((args.host, args.port), AnticWorkerHandler)
    try:
        if sys.stdout is not None:
            sys.stdout.write(f"[antic-worker] Listening on http://{args.host}:{args.port}\n")
            sys.stdout.flush()
    except Exception:
        pass
    try:
        SERVER_REF.serve_forever()
    finally:
        SERVER_REF.server_close()


if __name__ == "__main__":
    main()
''';
