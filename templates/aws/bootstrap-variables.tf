# Bootstrap Variables

variable "aws_region" {
  description = "AWS region for bootstrap resources"
  type        = string
  default     = "eu-west-1"
}

variable "project_name" {
  description = "Project name for resource naming"
  type        = string
  default     = "cybersec-playground"
}

variable "domain_name" {
  description = "Active Directory domain name"
  type        = string
  default     = "cybersec.local"
}

variable "domain_admin_password" {
  description = "Domain administrator password"
  type        = string
  sensitive   = true
}

# OpenVPN Configuration Variables
# Additional Security Settings
variable "enable_backup_retention" {
  description = "Enable backup retention for bootstrap resources"
  type        = bool
  default     = false
}

variable "resource_encryption" {
  description = "Enable encryption for all bootstrap resources"
  type        = bool
  default     = true
}
