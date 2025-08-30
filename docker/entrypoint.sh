#!/usr/bin/env bash
set -euo pipefail

# Default to API mode if not set
MODE="${MODE:-api}"

echo "[entrypoint] MODE=${MODE}"

if [ "$MODE" = "comfyui" ]; then
  # Launch ComfyUI on port 8188 (browser UI for experimenting)
  exec /workspace/comfyui_startup.sh
else
  # Launch FastAPI (our programmatic HTTP API) on port 8000
  exec uvicorn app.main:app --host 0.0.0.0 --port 8000
fi
