# Bootstrap stack outputs. bootstrap/bootstrap.sh reads the first two to
# write the lab's backend.tf and terraform.tfvars.

output "terraform_state_bucket" {
  description = "S3 bucket holding the lab's Terraform state"
  value       = aws_s3_bucket.terraform_state.bucket
}

output "domain_password_secret_arn" {
  description = "ARN of the domain administrator password secret"
  value       = aws_secretsmanager_secret.domain_admin_password.arn
}

output "terraform_execution_role_arn" {
  description = "ARN of the Terraform execution role"
  value       = aws_iam_role.terraform_execution.arn
}

output "aws_account_id" {
  description = "AWS account ID"
  value       = data.aws_caller_identity.current.account_id
}

output "get_domain_password" {
  description = "Command that prints the domain administrator password"
  value       = "aws secretsmanager get-secret-value --region ${var.aws_region} --secret-id ${aws_secretsmanager_secret.domain_admin_password.arn} --query SecretString --output text | jq -r .password"
}
