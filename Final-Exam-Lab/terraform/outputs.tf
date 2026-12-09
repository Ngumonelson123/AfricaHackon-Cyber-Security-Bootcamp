output "public_ip" {
  value = aws_instance.kali.public_ip
}

output "instance_id" {
  value = aws_instance.kali.id
}

output "ami" {
  value = "${data.aws_ami.kali.name} (${data.aws_ami.kali.id})"
}

output "ssh_allowed_from" {
  value = local.ssh_cidr
}

output "ssh" {
  value = "ssh -i kali-lab.pem kali@${aws_instance.kali.public_ip}"
}
