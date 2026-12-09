# ---------- Who am I / where am I ----------
data "http" "my_ip" {
  url = "https://checkip.amazonaws.com"
}

locals {
  ssh_cidr = var.allowed_cidr != "" ? var.allowed_cidr : "${chomp(data.http.my_ip.response_body)}/32"
}

data "aws_vpc" "default" {
  default = true
}

# Base image: official Debian 12 (no Marketplace subscription needed), converted to a
# full Kali Rolling install on first boot by user_data.sh.
# If you ever get the Kali Marketplace subscription working, set use_marketplace_kali = true.
data "aws_ami" "kali" {
  most_recent = true
  owners      = var.use_marketplace_kali ? ["aws-marketplace"] : ["136693071363"] # Debian
  filter {
    name   = "name"
    values = var.use_marketplace_kali ? ["debian-kali-last-snapshot-amd64-*"] : ["debian-12-amd64-*"]
  }
  filter {
    name   = "architecture"
    values = ["x86_64"]
  }
}

# ---------- SSH key (generated, saved locally, never committed) ----------
resource "tls_private_key" "kali" {
  algorithm = "ED25519"
}

resource "aws_key_pair" "kali" {
  key_name_prefix = "kali-exam-lab-"
  public_key      = tls_private_key.kali.public_key_openssh
}

resource "local_sensitive_file" "private_key" {
  content         = tls_private_key.kali.private_key_openssh
  filename        = "${path.module}/../kali-lab.pem"
  file_permission = "0600"
}

# ---------- Network: SSH from YOUR IP only. Targets are reached via SSH tunnel. ----------
resource "aws_security_group" "kali" {
  name_prefix = "kali-exam-lab-"
  description = "SSH from operator IP only"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [local.ssh_cidr]
  }

  egress {
    description = "All outbound (package installs, recon)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  lifecycle { create_before_destroy = true }
}

# ---------- The Kali box ----------
resource "aws_instance" "kali" {
  ami                                  = data.aws_ami.kali.id
  instance_type                        = var.instance_type
  key_name                             = aws_key_pair.kali.key_name
  vpc_security_group_ids               = [aws_security_group.kali.id]
  associate_public_ip_address          = true
  instance_initiated_shutdown_behavior = "stop"
  user_data = templatefile("${path.module}/user_data.sh", {
    convert_debian = !var.use_marketplace_kali
    desktop        = var.desktop
  })
  user_data_replace_on_change = false

  root_block_device {
    volume_size           = var.disk_gb
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }

  metadata_options {
    http_tokens   = "required" # IMDSv2 only
    http_endpoint = "enabled"
  }

  tags = { Name = "kali-exam-lab" }

  # Editing user_data.sh must never silently rebuild the VM (it would wipe your work).
  # To rebuild on purpose: terraform apply -replace=aws_instance.kali
  lifecycle { ignore_changes = [user_data, ami] }
}

# ---------- Cost guard: auto-stop when idle ----------
resource "aws_cloudwatch_metric_alarm" "idle_stop" {
  alarm_name          = "kali-exam-lab-idle-stop"
  alarm_description   = "Stop the Kali lab when idle"
  namespace           = "AWS/EC2"
  metric_name         = "CPUUtilization"
  statistic           = "Average"
  period              = 300
  evaluation_periods  = ceil(var.idle_stop_minutes / 5)
  threshold           = 3
  comparison_operator = "LessThanThreshold"
  dimensions          = { InstanceId = aws_instance.kali.id }
  alarm_actions       = ["arn:aws:automate:${var.region}:ec2:stop"]
}
