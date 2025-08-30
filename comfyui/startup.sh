#!/usr/bin/env bash
set -euo pipefail

cd /workspace/ComfyUI

# Optionally, you can download model checkpoints into a cache:
# mkdir -p /workspace/models

# Start ComfyUI bound to all interfaces so the port-forward works
python main.py --listen 0.0.0.0 --port 8188
