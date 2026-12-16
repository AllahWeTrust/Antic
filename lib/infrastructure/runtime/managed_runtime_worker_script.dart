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
import gc
import json
import os
import sys
import threading
import time
import traceback
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import torch
from PIL import Image
from diffusers import AutoPipelineForText2Image, AutoPipelineForImage2Image

STATE_LOCK = threading.Lock()
LOADED_PIPELINE = None
LOADED_MODEL_PATH = ""
LOADED_TASK = "text_to_image"
LOADED_DEVICE = "cpu"
LOADED_DTYPE = torch.float32
JOBS = {}
SERVER_REF = None


def _select_device_and_dtype():
    if torch.cuda.is_available():
        dtype = torch.bfloat16 if torch.cuda.is_bf16_supported() else torch.float16
        return "cuda", dtype
    if hasattr(torch.backends, "mps") and torch.backends.mps.is_available():
        return "mps", torch.float16
    return "cpu", torch.float32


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

        device, dtype = _select_device_and_dtype()
        cls = AutoPipelineForImage2Image if task in ("image_to_image", "image_editing") else AutoPipelineForText2Image
        local_only = os.path.isdir(model_path)
        pipe = cls.from_pretrained(
            model_path,
            torch_dtype=dtype,
            local_files_only=local_only,
            trust_remote_code=False,
            use_safetensors=True,
        )
        if device == "cuda" and cpu_offload:
            pipe.enable_model_cpu_offload()
        else:
            pipe = pipe.to(device)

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
        output_dir = req["output_dir"]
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

        kwargs = {
            "prompt": prompt,
            "num_inference_steps": steps,
            "guidance_scale": guidance,
            "num_images_per_prompt": batch_size,
            "callback_on_step_end": _step_cb,
        }
        if generator is not None:
            kwargs["generator"] = generator
        if neg_prompt and req.get("supports_negative_prompt", True):
            kwargs["negative_prompt"] = neg_prompt

        if task in ("image_to_image", "image_editing"):
            in_path = req.get("input_image_path")
            if not in_path or not os.path.isfile(in_path):
                raise ValueError("Input image is required for image-to-image/editing.")
            init_img = Image.open(in_path).convert("RGB").resize((width, height))
            kwargs["image"] = init_img
            kwargs["strength"] = float(req.get("denoise_strength", 0.75))
        else:
            kwargs["width"] = width
            kwargs["height"] = height

        job["stage"] = "Generating image..."
        job["progress"] = 0.15
        with STATE_LOCK:
            result = LOADED_PIPELINE(**kwargs)

        job["stage"] = "Saving output to workspace..."
        job["progress"] = 0.95
        saved = []
        ts = int(time.time() * 1000)
        for idx, img in enumerate(result.images):
            fname = f"antic_{ts}_{idx}.png"
            out_path = os.path.join(output_dir, fname)
            img.save(out_path, format="PNG")
            saved.append(out_path)

        job["output_paths"] = saved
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

    def do_GET(self):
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
                    _ = LOADED_PIPELINE(
                        prompt="health check",
                        num_inference_steps=1,
                        width=128,
                        height=128,
                        guidance_scale=0.0,
                    )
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
    global SERVER_REF
    parser = argparse.ArgumentParser()
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=18420)
    args = parser.parse_args()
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
