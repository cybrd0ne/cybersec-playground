# Windows Module Variables

variable "private_subnet2_id" {
  description = "ID of private subnet 2"
  type        = string
}

variable "domain_controller_ip" {
  description = "Address of the domain controller in private subnet 2"
  type        = string
}

variable "windows_client_ip" {
  description = "Address of the Windows client in private subnet 2"
  type        = string
}

variable "vpc_dns_ip" {
  description = "VPC resolver (VPC base + 2), the domain controller's DNS forwarder"
  type        = string
}

variable "windows_server_ami_id" {
  description = "AMI ID for Windows Server 2022"
  type        = string
}

variable "dc_instance_type" {
  description = "Instance type for the domain controller"
  type        = string
}

variable "client_instance_type" {
  description = "Instance type for the Windows client"
  type        = string
}

variable "key_pair_name" {
  description = "Key pair (RSA) to decrypt the initial Administrator password"
  type        = string
}

variable "windows_sg_id" {
  description = "Security group ID for the Windows domain"
  type        = string
}

variable "domain_name" {
  description = "Active Directory domain name"
  type        = string
}

variable "domain_password_secret_arn" {
  description = "Secrets Manager secret holding the domain admin password (JSON key: password)"
  type        = string
}

variable "aws_region" {
  description = "Region of the secret"
  type        = string
}

variable "environment" {
  description = "Environment name"
  type        = string
}

variable "vpn_username" {
  description = "Name of the deliberately weak domain account (same as the VPN username)"
  type        = string
}

# A training target, not a secret: a weak but policy-compliant password.
variable "dummy_password" {
  description = "Deliberately weak password of the training domain account (must meet the default complexity policy)"
  type        = string
  default     = "Password1"
}
