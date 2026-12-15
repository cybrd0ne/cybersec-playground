# Juice Shop Module Variables

variable "private_subnet1_id" {
  description = "ID of private subnet 1"
  type        = string
}

variable "private_ip" {
  description = "Address of the Juice Shop host in private subnet 1"
  type        = string
}

variable "amazon_linux_ami_id" {
  description = "AMI ID for Amazon Linux 2023"
  type        = string
}

variable "instance_type" {
  description = "Instance type for Juice Shop"
  type        = string
}

variable "key_pair_name" {
  description = "Key pair name for SSH access (ec2-user, over the VPN)"
  type        = string
}

variable "juiceshop_sg_id" {
  description = "Security group ID for Juice Shop"
  type        = string
}

variable "juiceshop_image" {
  description = "Container image of OWASP Juice Shop"
  type        = string
  default     = "bkimminich/juice-shop:latest"
}

variable "environment" {
  description = "Environment name"
  type        = string
}
