# Security Module Variables

variable "vpc_id" {
  description = "ID of the VPC"
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block of the VPC"
  type        = string
}

variable "management_cidr" {
  description = "CIDR allowed to reach pfSense SSH and web interface"
  type        = string
}

variable "vpn_cidr" {
  description = "OpenVPN client tunnel network"
  type        = string
}

variable "vpn_port" {
  description = "OpenVPN server port"
  type        = number
}

variable "vpn_protocol" {
  description = "OpenVPN protocol (udp or tcp)"
  type        = string
}

variable "environment" {
  description = "Environment name"
  type        = string
}
