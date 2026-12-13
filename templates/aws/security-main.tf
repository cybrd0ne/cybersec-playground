# Security groups. pfSense is the only host with a public address; the lab
# hosts accept traffic from inside the VPC and from VPN clients only.

# pfSense: management from management_cidr, OpenVPN from anywhere (it is the
# lab's entry point), and everything from the VPC on its LAN interfaces.
resource "aws_security_group" "pfsense" {
  name        = "${var.environment}-pfsense-sg"
  description = "pfSense firewall and OpenVPN server"
  vpc_id      = var.vpc_id

  ingress {
    description = "SSH (provisioning, administration)"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.management_cidr]
  }

  ingress {
    description = "pfSense web interface"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.management_cidr]
  }

  # Open to the internet on purpose: VPN clients connect from anywhere and
  # authenticate with the tls-auth key, the CA and a username and password.
  ingress {
    description = "OpenVPN"
    from_port   = var.vpn_port
    to_port     = var.vpn_port
    protocol    = var.vpn_protocol
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Lab subnets (LAN side: routed and NATed traffic)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [var.vpc_cidr]
  }

  egress {
    description = "All outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.environment}-pfsense-sg"
  }
}

# Juice Shop: everything from the lab and from VPN clients (it is a target).
resource "aws_security_group" "juiceshop" {
  name        = "${var.environment}-juiceshop-sg"
  description = "OWASP Juice Shop (intentionally vulnerable), lab and VPN only"
  vpc_id      = var.vpc_id

  ingress {
    description = "Lab subnets and VPN clients"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [var.vpc_cidr, var.vpn_cidr]
  }

  egress {
    description = "All outbound (through pfSense)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.environment}-juiceshop-sg"
  }
}

# Windows domain: everything from the lab and from VPN clients (AD, DNS,
# Kerberos, SMB, RDP, WinRM are all part of the exercises).
resource "aws_security_group" "windows" {
  name        = "${var.environment}-windows-sg"
  description = "Windows AD domain (training target), lab and VPN only"
  vpc_id      = var.vpc_id

  ingress {
    description = "Lab subnets and VPN clients"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [var.vpc_cidr, var.vpn_cidr]
  }

  egress {
    description = "All outbound (through pfSense)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.environment}-windows-sg"
  }
}
