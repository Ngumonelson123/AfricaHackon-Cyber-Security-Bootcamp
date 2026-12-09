variable "region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "instance_type" {
  description = "t3.large (2 vCPU / 8 GB) runs Kali plus the Docker practice targets comfortably"
  type        = string
  default     = "t3.large"
}

variable "disk_gb" {
  description = "Root volume size (tools + docker images need room)"
  type        = number
  default     = 80
}

variable "allowed_cidr" {
  description = "CIDR allowed to SSH in. Empty = auto-detect your current public IP (/32)."
  type        = string
  default     = ""
}

variable "idle_stop_minutes" {
  description = "Auto-STOP the instance after this many minutes of CPU < 3% (saves money if you forget)"
  type        = number
  default     = 60
}

variable "use_marketplace_kali" {
  description = "true = official Kali Marketplace AMI (needs subscription). false = Debian 12 converted to Kali on boot."
  type        = bool
  default     = false
}

variable "desktop" {
  description = "Install Kali XFCE desktop + xrdp (RDP via SSH tunnel on localhost:3389)"
  type        = bool
  default     = true
}
