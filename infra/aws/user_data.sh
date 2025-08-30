#!/usr/bin/env bash
set -eux

# ---- Basic packages ----
apt-get update
apt-get install -y ca-certificates curl gnupg lsb-release awscli

# ---- Install Docker ----
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
chmod a+r /etc/apt/keyrings/docker.gpg
echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] \
  https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo $UBUNTU_CODENAME) stable" \
  > /etc/apt/sources.list.d/docker.list

apt-get update
apt-get install -y docker-ce docker-ce-cli containerd.io

# ---- NVIDIA Container Toolkit ----
distribution=$(. /etc/os-release;echo $ID$VERSION_ID) && \
  curl -fsSL https://nvidia.github.io/libnvidia-container/gpgkey | \
    gpg --dearmor -o /usr/share/keyrings/nvidia-container-toolkit-keyring.gpg && \
  curl -fsSL https://nvidia.github.io/libnvidia-container/$distribution/libnvidia-container.list | \
    sed 's#deb https://#deb [signed-by=/usr/share/keyrings/nvidia-container-toolkit-keyring.gpg] https://#g' \
    > /etc/apt/sources.list.d/nvidia-container-toolkit.list
apt-get update
apt-get install -y nvidia-container-toolkit

nvidia-ctk runtime configure --runtime=docker
systemctl restart docker

# ---- (Optional) ECR login if using ECR ----
# aws ecr get-login-password | docker login --username AWS --password-stdin <account>.dkr.ecr.<region>.amazonaws.com || true

# ---- Pull and run your image ----
docker pull ${CONTAINER_IMAGE} || true

# Create a cache dir on the host and mount it (speeds up repeated runs)
mkdir -p /opt/creatorx-cache

# MODE can be 'api' or 'comfyui' (you can change Terraform var.mode before apply)
docker run -d --gpus all \
  --name creatorx \
  -e MODE=${MODE} \
  -p 8188:8188 -p 8000:8000 \
  -v /opt/creatorx-cache:/workspace/cache \
  ${CONTAINER_IMAGE}
