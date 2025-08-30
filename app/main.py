# app/main.py
# ------------------------------------------------------------------------------------
# This file defines a small FastAPI server that loads a Diffusers "pipeline"
# (a ready-made model bundle) ONCE at startup and then serves an HTTP endpoint
# to generate images. This keeps the per-request latency low.
#
# Why "pipeline"? Diffusers pipelines combine all the moving parts (UNet model,
# VAE encoder/decoder, text encoder, scheduler) into a single, easy-to-call object.
#
# We use the "stabilityai/sd-turbo" model by default because it's fast and
# good for demos (it can produce usable results in ~4-10 steps).
# You can switch to SDXL or other models by changing MODEL_ID below.
# ------------------------------------------------------------------------------------

from fastapi import FastAPI, HTTPException
from fastapi.responses import FileResponse
from pydantic import BaseModel, Field
from typing import Optional
import os
import uuid
from pathlib import Path

import torch
from diffusers import StableDiffusionPipeline  # text-to-image pipeline

# -------------------------------
# Global configuration
# -------------------------------

# MODEL_ID can be overridden with an environment variable at runtime:
#   docker run -e MODEL_ID="stabilityai/sd-turbo" ...
MODEL_ID = os.environ.get("MODEL_ID", "stabilityai/sd-turbo")

# Where to save generated images inside the container
OUTPUT_DIR = Path(os.environ.get("OUTPUT_DIR", "/workspace/outputs"))
OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

# Device selection: prefer GPU ("cuda") if available, else CPU.
DEVICE = "cuda" if torch.cuda.is_available() else "cpu"

# Global singleton for the pipeline. We load it once at import time so that
# the model is ready before the first request arrives.
# If you prefer, you can lazy-load on the first request instead.
pipe: Optional[StableDiffusionPipeline] = None


def load_pipeline() -> StableDiffusionPipeline:
    """
    Download + initialize the Diffusers pipeline.
    - torch_dtype=float16 reduces VRAM usage & speeds things up on GPU.
    - We move it to GPU if available.
    - Some optional "memory tricks" (attention slicing) help on small GPUs.
    """
    print(f"[startup] Loading pipeline: {MODEL_ID} on device: {DEVICE}")
    pipeline = StableDiffusionPipeline.from_pretrained(
        MODEL_ID,
        torch_dtype=torch.float16 if DEVICE == "cuda" else torch.float32,
        # disable HF's default safety checker to reduce overhead; add your own if needed
        safety_checker=None,
    )

    if DEVICE == "cuda":
        pipeline = pipeline.to("cuda")
        # Memory optimizations (optional and safe):
        pipeline.enable_attention_slicing()
        # pipeline.enable_xformers_memory_efficient_attention()  # enable this if you install xformers

    return pipeline


# Initialize the pipeline at import time (before the server starts listening)
pipe = load_pipeline()

# -------------------------------
# FastAPI app + request schema
# -------------------------------

app = FastAPI(
    title="creatorx.ai demo API",
    version="0.2.0",
    description=(
        "A tiny, practical FastAPI server that wraps a Diffusers text-to-image pipeline. "
        "Use /generate_image to create images from prompts."
    ),
)


class Txt2ImgRequest(BaseModel):
    """
    The input JSON you POST to /generate_image.

    - prompt:         what you want to generate
    - negative_prompt:what you want to AVOID (optional)
    - steps:          how many denoising steps (more = slower but usually better)
    - guidance_scale: how strongly to follow the text prompt (typical 1.0 - 8.0)
    - width/height:   must be multiples of 8; some models prefer 512x512, 768x768, etc.
    - seed:           for reproducibility; use the same seed to get similar outputs
    """
    prompt: str = Field(...,
                        description="What to generate, e.g. 'A futuristic city at sunset'")
    negative_prompt: Optional[str] = Field(
        None, description="Things to avoid (optional)")
    steps: int = Field(
        8, ge=1, le=100, description="Number of diffusion steps")
    guidance_scale: float = Field(
        2.0, ge=0.0, le=20.0, description="Prompt strength")
    width: int = Field(512, ge=64, le=2048,
                       description="Image width (multiple of 8)")
    height: int = Field(512, ge=64, le=2048,
                        description="Image height (multiple of 8)")
    seed: Optional[int] = Field(None, description="Seed for reproducibility")


@app.get("/health")
def health():
    """Lightweight liveness/readiness check for monitoring."""
    return {"ok": True, "device": DEVICE, "model_id": MODEL_ID}


@app.post("/generate_image")
def generate_image(req: Txt2ImgRequest):
    """
    Main endpoint: generates one image and returns it as a PNG file.

    Steps:
      1) Validate width/height multiples of 8 (required by diffusion backbones)
      2) Build a torch.Generator if a seed is provided
      3) Call the Diffusers pipeline
      4) Save the image to disk and return it as a FileResponse
    """
    # 1) Basic shape validation
    if req.width % 8 != 0 or req.height % 8 != 0:
        raise HTTPException(
            status_code=400, detail="width and height must be multiples of 8")

    # 2) Optional seed for reproducibility
    generator = None
    if req.seed is not None:
        # torch.Generator allows reproducible random noise on GPU/CPU
        generator = torch.Generator(device=DEVICE).manual_seed(int(req.seed))

    # 3) Run the pipeline
    try:
        # autocast helps speed/VRAM on GPU with float16
        autocast_ctx = torch.autocast(
            "cuda") if DEVICE == "cuda" else contextlib.nullcontext()
    except Exception:
        # If autocast isn't available (CPU), just bypass it
        import contextlib
        autocast_ctx = contextlib.nullcontext()

    with autocast_ctx:
        result = pipe(
            prompt=req.prompt,
            negative_prompt=req.negative_prompt,
            num_inference_steps=req.steps,
            guidance_scale=req.guidance_scale,
            width=req.width,
            height=req.height,
            generator=generator,
        )

    image = result.images[0]  # PIL.Image

    # 4) Save + return file
    filename = f"{uuid.uuid4().hex}.png"
    out_path = OUTPUT_DIR / filename
    image.save(out_path)

    # FileResponse streams the image back with correct headers
    return FileResponse(
        path=str(out_path),
        media_type="image/png",
        filename=filename,
    )
