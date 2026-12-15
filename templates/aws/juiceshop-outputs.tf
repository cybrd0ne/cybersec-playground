# Juice Shop Module Outputs

output "juiceshop_instance_id" {
  description = "Instance ID of the Juice Shop host"
  value       = aws_instance.juiceshop.id
}

output "juiceshop_private_ip" {
  description = "Private IP of the Juice Shop host"
  value       = aws_instance.juiceshop.private_ip
}
