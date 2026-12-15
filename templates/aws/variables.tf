# Lab root module variables. bootstrap/bootstrap.sh writes terraform.tfvars
# with the values that have no default.

variable "aws_region" {
  description = "AWS region for the lab"
  type        = string
  default     = "eu-west-1"
}

variable "environment" {
  description = "Environment name, the prefix of every resource name"
  type        = string
  default     = "cybersec-lab"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,30}$", var.environment))
    error_message = "environment is 2-31 lower-case letters, digits or hyphens, starting with a letter."
  }
}

variable "owner" {
  description = "Owner tag of every resource"
  type        = string
  default     = "cybersec-team"
}

# --- Network ---------------------------------------------------------------------

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidr" {
  description = "CIDR block for the public subnet (pfSense WAN)"
  type        = string
  default     = "10.0.1.0/24"
}

variable "private_subnet1_cidr" {
  description = "CIDR block for private subnet 1 (Juice Shop)"
  type        = string
  default     = "10.0.2.0/24"
}

variable "private_subnet2_cidr" {
  description = "CIDR block for private subnet 2 (Windows domain)"
  type        = string
  default     = "10.0.3.0/24"
}

variable "management_cidr" {
  description = "Your public address as a CIDR (for example 203.0.113.7/32): the only source allowed to reach pfSense SSH and its web interface"
  type        = string

  validation {
    condition     = can(cidrhost(var.management_cidr, 0)) && !startswith(var.management_cidr, "0.0.0.0/")
    error_message = "management_cidr must be a CIDR for your own address (for example 203.0.113.7/32), never 0.0.0.0/0."
  }
}

# --- VPN -------------------------------------------------------------------------

variable "vpn_username" {
  description = "OpenVPN username; also the name of the deliberately weak domain account"
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9._-]{1,19}$", var.vpn_username))
    error_message = "vpn_username is 2-20 lower-case letters, digits, dots, hyphens or underscores, starting with a letter."
  }
}

variable "vpn_port" {
  description = "OpenVPN server port"
  type        = number
  default     = 1194
}

variable "vpn_protocol" {
  description = "OpenVPN protocol (udp or tcp)"
  type        = string
  default     = "udp"

  validation {
    condition     = contains(["udp", "tcp"], var.vpn_protocol)
    error_message = "vpn_protocol is udp or tcp."
  }
}

variable "vpn_cidr" {
  description = "OpenVPN client tunnel network (must not overlap the VPC or your local network)"
  type        = string
  default     = "10.8.0.0/24"
}

# --- Instances -------------------------------------------------------------------

variable "pfsense_instance_type" {
  description = "Instance type for pfSense (three network interfaces: t3.medium or larger)"
  type        = string
  default     = "t3.medium"
}

variable "juiceshop_instance_type" {
  description = "Instance type for Juice Shop"
  type        = string
  default     = "t3.small"
}

variable "dc_instance_type" {
  description = "Instance type for the domain controller"
  type        = string
  default     = "t3.medium"
}

variable "client_instance_type" {
  description = "Instance type for the Windows client"
  type        = string
  default     = "t3.small"
}

# --- Active Directory -------------------------------------------------------------

variable "domain_name" {
  description = "Active Directory domain name"
  type        = string
  default     = "cybersec.local"
}

variable "domain_password_secret_arn" {
  description = "ARN of the Secrets Manager secret (bootstrap stack) holding the domain admin password"
  type        = string
}
