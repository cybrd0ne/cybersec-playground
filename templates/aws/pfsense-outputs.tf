# pfSense Module Outputs

output "pfsense_instance_id" {
  description = "Instance ID of pfSense"
  value       = aws_instance.pfsense.id
}

output "pfsense_public_ip" {
  description = "Elastic IP of pfSense (web interface, SSH, OpenVPN)"
  value       = aws_eip.pfsense.public_ip
}

output "pfsense_lan1_ip" {
  description = "pfSense address in private subnet 1"
  value       = local.lan1_ip
}

output "pfsense_lan2_ip" {
  description = "pfSense address in private subnet 2"
  value       = local.lan2_ip
}

output "vpn_endpoint" {
  description = "OpenVPN endpoint"
  value       = "${aws_eip.pfsense.public_ip}:${var.vpn_port}/${var.vpn_protocol}"
}

output "vpn_profile_path" {
  description = "OpenVPN client profile written by Terraform"
  value       = local_sensitive_file.vpn_profile.filename
}

output "vpn_password" {
  description = "Password of the VPN user"
  value       = random_password.vpn_user.result
  sensitive   = true
}

output "pfsense_admin_password" {
  description = "Password of the pfSense web interface user admin"
  value       = random_password.pfsense_admin.result
  sensitive   = true
}

output "lab_credentials_secret_arn" {
  description = "Secrets Manager secret holding the VPN and pfSense credentials"
  value       = aws_secretsmanager_secret.lab_credentials.arn
}
