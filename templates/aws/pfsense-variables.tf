# pfSense Module Variables

variable "environment" {
  description = "Environment name, prefix of every resource name"
  type        = string
}

variable "public_subnet_id" {
  description = "ID of the public subnet (pfSense WAN)"
  type        = string
}

variable "public_subnet_cidr" {
  description = "CIDR of the public subnet; pfSense WAN takes its .10 address"
  type        = string
}

variable "private_subnet1_id" {
  description = "ID of private subnet 1 (pfSense LAN, Juice Shop)"
  type        = string
}

variable "private_subnet1_cidr" {
  description = "CIDR of private subnet 1; pfSense LAN takes its .10 address"
  type        = string
}

variable "private_subnet2_id" {
  description = "ID of private subnet 2 (pfSense LAN2, Windows domain)"
  type        = string
}

variable "private_subnet2_cidr" {
  description = "CIDR of private subnet 2; pfSense LAN2 takes its .10 address"
  type        = string
}

variable "private1_route_table_id" {
  description = "Route table of private subnet 1; its default route points at pfSense LAN"
  type        = string
}

variable "private2_route_table_id" {
  description = "Route table of private subnet 2; its default route points at pfSense LAN2"
  type        = string
}

variable "pfsense_ami_id" {
  description = "AMI ID for pfSense Plus (AWS Marketplace, subscription required)"
  type        = string
}

variable "instance_type" {
  description = "Instance type for pfSense"
  type        = string
}

variable "key_pair_name" {
  description = "EC2 key pair installed for the admin user"
  type        = string
}

variable "ssh_private_key_pem" {
  description = "Private key of the key pair, used to configure pfSense over SSH"
  type        = string
  sensitive   = true
}

variable "ssh_private_key_path" {
  description = "File holding that private key, for the SSH readiness check"
  type        = string
}

variable "aws_region" {
  description = "Region of the instance (console log of the readiness check)"
  type        = string
}

variable "pfsense_sg_id" {
  description = "Security group ID for pfSense"
  type        = string
}

variable "management_cidr" {
  description = "CIDR allowed to reach SSH and the web interface"
  type        = string
}

variable "vpn_username" {
  description = "OpenVPN username"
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

variable "vpn_cidr" {
  description = "OpenVPN client tunnel network"
  type        = string
}

variable "domain_name" {
  description = "Active Directory domain, pushed to VPN clients as their DNS domain"
  type        = string
}

variable "domain_controller_ip" {
  description = "Domain controller address, pushed to VPN clients as their first DNS server"
  type        = string
}

variable "output_dir" {
  description = "Directory the VPN client profile is written to"
  type        = string
}
