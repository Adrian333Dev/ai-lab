# docker/Dockerfile
# ------------------------------------------------------------------------------------------------
# We start from an official PyTorch image that already includes CUDA 12.1 runtime + cuDNN.
# This keeps driver/library compatibility simple on GPU machines.
# ------------------------------------------------------------------------------------------------
FROM pytorch/pytorch:2.3.1-cuda12.1-cudnn8-runtime
# ---- System packages ----
# - git: to clone ComfyUI
# - ffmpeg: very common need in image/video workflows
# - tini: small init to handle signals cleanly (useful for Docker)
RUN apt-get update && \
    apt-get install -y --no-install-recommends git wget curl ca-certificates \
                       ffmpeg tini && \
    rm -rf /var/lib/apt/lists/*

# ---- Safer non-root user ----
RUN useradd -m -u 1000 runner
WORKDIR /workspace
RUN chown -R runner:runner /workspace
USER runner

# ---- Python deps ----
COPY --chown=runner:runner docker/requirements.txt /workspace/requirements.txt
RUN pip install --no-cache-dir -r /workspace/requirements.txt

# ---- ComfyUI (UI mode) ----
RUN git clone https://github.com/comfyanonymous/ComfyUI.git /workspace/ComfyUI

# ---- FastAPI app (API mode) ----
COPY --chown=runner:runner app /workspace/app

# ---- Startup scripts ----
COPY --chown=runner:runner comfyui/startup.sh /workspace/comfyui_startup.sh
COPY --chown=runner:runner docker/entrypoint.sh /workspace/entrypoint.sh
RUN chmod +x /workspace/*.sh

# ---- Expose ports ----
# 8188 = ComfyUI; 8000 = FastAPI
EXPOSE 8188 8000

# ---- Default entrypoint ----
ENTRYPOINT ["/usr/bin/tini", "--", "/workspace/entrypoint.sh"]
    