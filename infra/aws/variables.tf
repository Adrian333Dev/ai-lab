variable "project_name" {
  type    = string
  default = "creatorx"
}

variable "region" {
  type    = string
  default = "us-east-1"
}

# Choose your image (ECR or Docker Hub)
variable "container_image" {
  type    = string
  default = "public.ecr.aws/youracct/creatorx:latest"
}
variable "mode" {
  type    = string
  default = "api"
} # "api" or "comfyui"

# Limit to cheap 24GB GPUs first; add more types if you want
variable "instance_types" {
  type    = list(string)
  default = ["g6.xlarge", "g5.xlarge"]
}

# Set a max price cap (optional). If capacity costs more, AWS won't launch it.
variable "spot_max_price" {
  type    = string
  default = "0.50"
} # USD/hour per instance

# Use an Ubuntu DLAMI with CUDA-compatible drivers (update if needed)
variable "ami_id" {
  type    = string
  default = ""
} # If empty, will look up latest in main.tf
