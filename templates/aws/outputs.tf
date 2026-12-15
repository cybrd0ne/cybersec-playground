# Lab root module outputs: how to reach the lab.

output "aws_region" {
  description = "AWS region of the lab"
  value       = var.aws_region
}

output "pfsense_public_ip" {
  description = "Elastic IP of pfSense"
  value       = module.pfsense.pfsense_public_ip
}

output "pfsense_web_url" {
  description = "pfSense web interface (from management_cidr only); user admin"
  value       = "https://${module.pfsense.pfsense_public_ip}"
}

output "vpn_endpoint" {
  description = "OpenVPN endpoint"
  value       = module.pfsense.vpn_endpoint
}

output "vpn_profile_path" {
  description = "OpenVPN client profile to import (Tunnelblick, OpenVPN Connect)"
  value       = module.pfsense.vpn_profile_path
}

output "vpn_username" {
  description = "VPN username"
  value       = var.vpn_username
}

output "vpn_password" {
  description = "VPN password (also inside the profile): terraform output -raw vpn_password"
  value       = module.pfsense.vpn_password
  sensitive   = true
}

output "pfsense_admin_password" {
  description = "pfSense web interface password for admin: terraform output -raw pfsense_admin_password"
  value       = module.pfsense.pfsense_admin_password
  sensitive   = true
}

output "lab_credentials_secret_arn" {
  description = "Secrets Manager secret with the VPN and pfSense credentials"
  value       = module.pfsense.lab_credentials_secret_arn
}

output "ssh_private_key_path" {
  description = "SSH key for admin@pfSense and ec2-user@Juice Shop; decrypts the Windows Administrator password"
  value       = local_sensitive_file.ssh_private_key.filename
}

output "juiceshop_url" {
  description = "Juice Shop, over the VPN"
  value       = "http://${module.juiceshop.juiceshop_private_ip}:3000"
}

output "domain_controller_ip" {
  description = "Domain controller (RDP, LDAP, DNS), over the VPN"
  value       = module.windows_ad.domain_controller_private_ip
}

output "windows_client_ip" {
  description = "Windows client (RDP), over the VPN"
  value       = module.windows_ad.windows_client_private_ip
}

output "domain_name" {
  description = "Active Directory domain; sign in as Administrator with the password in the bootstrap secret"
  value       = var.domain_name
}

output "next_steps" {
  description = "How to connect"
  value       = <<-EOT
    1. import ${module.pfsense.vpn_profile_path} into Tunnelblick or OpenVPN Connect
    2. connect: the profile carries the certificate and the credentials (user ${var.vpn_username})
    3. Juice Shop: http://${module.juiceshop.juiceshop_private_ip}:3000 (ready about 5 minutes after apply)
    4. RDP to ${module.windows_ad.domain_controller_private_ip} (DC) or ${module.windows_ad.windows_client_private_ip} (client) as ${var.domain_name}\Administrator
       (the domain is ready about 30-45 minutes after apply; the client joins after that)
    5. pfSense: https://${module.pfsense.pfsense_public_ip} as admin (terraform output -raw pfsense_admin_password)
    6. When done: ./destroy.sh
  EOT
}
