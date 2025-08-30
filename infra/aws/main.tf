terraform {
  required_version = ">= 1.5.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.50"
    }
    tls = {
      source = "hashicorp/tls"
      version = "~> 4.0"
    }
  }
}

provider "aws" {
  region = var.region
}

locals {
  name = "${var.project_name}-gpu"
}

# --- Simple VPC (default VPC) to keep starter minimal ---
data "aws_vpc" "default" {
  default = true
}
data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

# --- Security Group: egress only ---
resource "aws_security_group" "egress_only" {
  name        = "${local.name}-sg"
  description = "Egress-only SG"
  vpc_id      = data.aws_vpc.default.id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# --- IAM Role for EC2 with SSM + optional ECR pull ---
data "aws_iam_policy_document" "assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "ec2_role" {
  name               = "${local.name}-role"
  assume_role_policy = data.aws_iam_policy_document.assume.json
}

# SSM (shell/port-forward), ECR pull, and S3 read (adjust as needed)
resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.ec2_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}
resource "aws_iam_role_policy_attachment" "ecr_read" {
  role       = aws_iam_role.ec2_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
}
resource "aws_iam_role_policy_attachment" "s3_read" {
  role       = aws_iam_role.ec2_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonS3ReadOnlyAccess"
}
resource "aws_iam_instance_profile" "ec2_profile" {
  name = "${local.name}-profile"
  role = aws_iam_role.ec2_role.name
}

# --- AMI lookup: Ubuntu 22.04 GPU-friendly (adjust if you have a preferred DLAMI) ---
data "aws_ami" "ubuntu_gpu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-jammy-22.04-amd64-server-*"]
  }
}

# pick AMI: var.ami_id if set, else Ubuntu
locals {
  ami_id = length(var.ami_id) > 0 ? var.ami_id : data.aws_ami.ubuntu_gpu.id
}

# --- Launch Template ---
resource "aws_launch_template" "lt" {
  name_prefix   = "${local.name}-lt-"
  image_id      = local.ami_id
  instance_type = var.instance_types[0]
  iam_instance_profile {
    name = aws_iam_instance_profile.ec2_profile.name
  }
  network_interfaces {
    security_groups = [aws_security_group.egress_only.id]
  }
  user_data = base64encode(templatefile("${path.module}/user_data.sh", {
    CONTAINER_IMAGE = var.container_image
    MODE            = var.mode
  }))
}

# --- Auto Scaling Group (Spot only) w/ mixed instances ---
resource "aws_autoscaling_group" "asg" {
  name                      = "${local.name}-asg"
  max_size                  = 1
  min_size                  = 0
  desired_capacity          = 1
  vpc_zone_identifier       = data.aws_subnets.default.ids
  health_check_type         = "EC2"
  health_check_grace_period = 120

  mixed_instances_policy {
    instances_distribution {
      on_demand_percentage_above_base_capacity = 0
      spot_allocation_strategy                 = "price-capacity-optimized"
      spot_instance_pools                      = 2
      spot_max_price                           = var.spot_max_price
    }

    launch_template {
      launch_template_specification {
        launch_template_id = aws_launch_template.lt.id
        version            = "$Latest"
      }
      dynamic "override" {
        for_each = var.instance_types
        content {
          instance_type = override.value
        }
      }
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}

output "instance_connect_howto" {
  value = "Use SSM: aws ssm start-session --target <instance-id>"
}
