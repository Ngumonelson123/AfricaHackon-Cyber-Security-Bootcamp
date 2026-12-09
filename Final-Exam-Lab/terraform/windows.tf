# ============================================================================
# Windows victim/analysis VM (module 15 Malware, module 16 Threat Hunting).
# - Reached by RDP THROUGH the Kali box (SSH tunnel) OR from your IP directly.
# - Sysmon + olafhartong config installed on first boot.
# - Same subnet as Kali, so Kali can attack it on the private IP.
# Set enable_windows = false to skip it.
# ============================================================================
variable "enable_windows" {
  type    = bool
  default = true
}

variable "windows_instance_type" {
  type    = string
  default = "t3.large"
}

variable "windows_password" {
  description = "Administrator password for the lab Windows box (lab use only)."
  type        = string
  default     = "ExamLab!2026#Win"
  sensitive   = true
}

data "aws_ami" "windows" {
  count       = var.enable_windows ? 1 : 0
  most_recent = true
  owners      = ["amazon"]
  filter {
    name   = "name"
    values = ["Windows_Server-2022-English-Full-Base-*"]
  }
}

resource "aws_security_group" "windows" {
  count       = var.enable_windows ? 1 : 0
  name_prefix = "win-exam-lab-"
  description = "RDP from operator IP; everything from Kali"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "RDP from operator"
    from_port   = 3389
    to_port     = 3389
    protocol    = "tcp"
    cidr_blocks = [local.ssh_cidr]
  }
  ingress {
    description     = "All from Kali (attacks, C2, scanning)"
    from_port       = 0
    to_port         = 0
    protocol        = "-1"
    security_groups = [aws_security_group.kali.id]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
  lifecycle { create_before_destroy = true }
}

resource "aws_instance" "windows" {
  count                                = var.enable_windows ? 1 : 0
  ami                                  = data.aws_ami.windows[0].id
  instance_type                        = var.windows_instance_type
  # No key_name: Windows won't accept the ED25519 key, and we set the password via user_data.
  vpc_security_group_ids               = [aws_security_group.windows[0].id]
  associate_public_ip_address          = true
  instance_initiated_shutdown_behavior = "stop"
  get_password_data                    = false

  user_data = <<-PS
    <powershell>
    # Lab Administrator password
    net user Administrator "${var.windows_password}"
    # Enable RDP
    Set-ItemProperty -Path 'HKLM:\System\CurrentControlSet\Control\Terminal Server' -Name 'fDenyTSConnections' -Value 0
    Enable-NetFirewallRule -DisplayGroup 'Remote Desktop'
    # Sysmon + olafhartong modular config
    $t = 'C:\Tools'; New-Item -ItemType Directory -Force -Path $t | Out-Null
    try {
      Invoke-WebRequest -Uri 'https://download.sysinternals.com/files/Sysmon.zip' -OutFile "$t\Sysmon.zip"
      Expand-Archive "$t\Sysmon.zip" -DestinationPath "$t\Sysmon" -Force
      Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/olafhartong/sysmon-modular/master/sysmonconfig.xml' -OutFile "$t\sysmonconfig.xml"
      & "$t\Sysmon\Sysmon64.exe" -accepteula -i "$t\sysmonconfig.xml"
    } catch {}
    # Velociraptor client collector (optional, present for TH labs)
    try {
      $u = (Invoke-RestMethod 'https://api.github.com/repos/Velocidex/velociraptor/releases/latest').assets | Where-Object { $_.name -like '*windows-amd64.exe' } | Select-Object -First 1 -ExpandProperty browser_download_url
      Invoke-WebRequest -Uri $u -OutFile "$t\velociraptor.exe"
    } catch {}
    New-Item -ItemType File -Path 'C:\WIN_LAB_READY' -Force | Out-Null
    </powershell>
    <persist>true</persist>
  PS

  root_block_device {
    volume_size           = 50
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }
  metadata_options {
    http_tokens   = "required"
    http_endpoint = "enabled"
  }
  tags = { Name = "windows-exam-lab" }
  lifecycle { ignore_changes = [user_data, ami] }
}

resource "aws_cloudwatch_metric_alarm" "win_idle_stop" {
  count               = var.enable_windows ? 1 : 0
  alarm_name          = "windows-exam-lab-idle-stop"
  namespace           = "AWS/EC2"
  metric_name         = "CPUUtilization"
  statistic           = "Average"
  period              = 300
  evaluation_periods  = ceil(var.idle_stop_minutes / 5)
  threshold           = 3
  comparison_operator = "LessThanThreshold"
  dimensions          = { InstanceId = aws_instance.windows[0].id }
  alarm_actions       = ["arn:aws:automate:${var.region}:ec2:stop"]
}

output "windows_public_ip" {
  value = var.enable_windows ? aws_instance.windows[0].public_ip : "disabled"
}
output "windows_private_ip" {
  value = var.enable_windows ? aws_instance.windows[0].private_ip : "disabled"
}
output "windows_rdp" {
  value = var.enable_windows ? "RDP ${aws_instance.windows[0].public_ip}:3389  user: Administrator  pass: (terraform output -raw windows_password)" : "disabled"
}
output "windows_password" {
  value     = var.windows_password
  sensitive = true
}
