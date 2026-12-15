# Lab root module: network, security groups, pfSense with OpenVPN, Juice Shop
# and a Windows domain. Laid out by bootstrap/bootstrap.sh as
# projects/<name>/main.tf with the modules under modules/.
#
# Everything billable is created here, so `terraform destroy` (or destroy.sh)
# removes it; the bootstrap stack keeps only the state bucket and the domain
# admin secret.

terraform {
  required_version = ">= 1.11"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Environment = var.environment
      Project     = "CybersecurityLab"
      Owner       = var.owner
      ManagedBy   = "Terraform"
    }
  }
}

locals {
  juiceshop_ip         = cidrhost(var.private_subnet1_cidr, 20)
  domain_controller_ip = cidrhost(var.private_subnet2_cidr, 30)
  windows_client_ip    = cidrhost(var.private_subnet2_cidr, 20)
  vpc_dns_ip           = cidrhost(var.vpc_cidr, 2)
}

data "aws_availability_zones" "available" {
  state = "available"
}

# pfSense Plus from the AWS Marketplace (a subscription in the account is required).
data "aws_ami" "pfsense" {
  most_recent = true
  owners      = ["679593333241"]

  filter {
    name   = "name"
    values = ["pfSense-plus-ec2*"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["137112412989"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023*-x86_64"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

data "aws_ami" "windows_server" {
  most_recent = true
  owners      = ["801119661308"]

  filter {
    name   = "name"
    values = ["Windows_Server-2022-English-Full-Base-*"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# --- SSH key pair (RSA: Windows decrypts its initial password with it) --------

resource "tls_private_key" "ssh" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "aws_key_pair" "lab" {
  key_name   = "${var.environment}-key"
  public_key = tls_private_key.ssh.public_key_openssh

  tags = {
    Name = "${var.environment}-key"
  }
}

resource "local_sensitive_file" "ssh_private_key" {
  filename        = "${path.root}/${var.environment}-ssh.pem"
  content         = tls_private_key.ssh.private_key_pem
  file_permission = "0600"
}

# --- Modules -------------------------------------------------------------------

module "network" {
  source = "./modules/network"

  vpc_cidr             = var.vpc_cidr
  public_subnet_cidr   = var.public_subnet_cidr
  private_subnet1_cidr = var.private_subnet1_cidr
  private_subnet2_cidr = var.private_subnet2_cidr
  availability_zone    = data.aws_availability_zones.available.names[0]
  environment          = var.environment
}

module "security_groups" {
  source = "./modules/security"

  vpc_id          = module.network.vpc_id
  vpc_cidr        = var.vpc_cidr
  management_cidr = var.management_cidr
  vpn_cidr        = var.vpn_cidr
  vpn_port        = var.vpn_port
  vpn_protocol    = var.vpn_protocol
  environment     = var.environment
}

module "pfsense" {
  source = "./modules/pfsense"

  environment             = var.environment
  public_subnet_id        = module.network.public_subnet_id
  public_subnet_cidr      = var.public_subnet_cidr
  private_subnet1_id      = module.network.private_subnet1_id
  private_subnet1_cidr    = var.private_subnet1_cidr
  private_subnet2_id      = module.network.private_subnet2_id
  private_subnet2_cidr    = var.private_subnet2_cidr
  private1_route_table_id = module.network.private1_route_table_id
  private2_route_table_id = module.network.private2_route_table_id
  pfsense_ami_id          = data.aws_ami.pfsense.id
  instance_type           = var.pfsense_instance_type
  key_pair_name           = aws_key_pair.lab.key_name
  ssh_private_key_pem     = tls_private_key.ssh.private_key_pem
  ssh_private_key_path    = local_sensitive_file.ssh_private_key.filename
  aws_region              = var.aws_region
  pfsense_sg_id           = module.security_groups.pfsense_sg_id
  management_cidr         = var.management_cidr
  vpn_username            = var.vpn_username
  vpn_port                = var.vpn_port
  vpn_protocol            = var.vpn_protocol
  vpn_cidr                = var.vpn_cidr
  domain_name             = var.domain_name
  domain_controller_ip    = local.domain_controller_ip
  output_dir              = path.root
}

module "juiceshop" {
  source = "./modules/juiceshop"

  private_subnet1_id  = module.network.private_subnet1_id
  private_ip          = local.juiceshop_ip
  amazon_linux_ami_id = data.aws_ami.amazon_linux.id
  instance_type       = var.juiceshop_instance_type
  key_pair_name       = aws_key_pair.lab.key_name
  juiceshop_sg_id     = module.security_groups.juiceshop_sg_id
  environment         = var.environment
}

module "windows_ad" {
  source = "./modules/windows"

  private_subnet2_id         = module.network.private_subnet2_id
  domain_controller_ip       = local.domain_controller_ip
  windows_client_ip          = local.windows_client_ip
  vpc_dns_ip                 = local.vpc_dns_ip
  windows_server_ami_id      = data.aws_ami.windows_server.id
  dc_instance_type           = var.dc_instance_type
  client_instance_type       = var.client_instance_type
  key_pair_name              = aws_key_pair.lab.key_name
  windows_sg_id              = module.security_groups.windows_sg_id
  domain_name                = var.domain_name
  domain_password_secret_arn = var.domain_password_secret_arn
  aws_region                 = var.aws_region
  environment                = var.environment
  vpn_username               = var.vpn_username
}
