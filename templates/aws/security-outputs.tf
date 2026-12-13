# Security Module Outputs

output "pfsense_sg_id" {
  description = "Security group ID for pfSense"
  value       = aws_security_group.pfsense.id
}

output "juiceshop_sg_id" {
  description = "Security group ID for Juice Shop"
  value       = aws_security_group.juiceshop.id
}

output "windows_sg_id" {
  description = "Security group ID for the Windows domain"
  value       = aws_security_group.windows.id
}
