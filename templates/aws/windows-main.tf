# Windows module: a domain controller (new forest) and a domain-joined client
# in private subnet 2 behind pfSense. Both read the domain admin password from
# Secrets Manager at boot, so it never appears in user data.

locals {
  netbios_name = upper(substr(split(".", var.domain_name)[0], 0, 15))
}

# --- Read access to the domain admin secret, nothing else ----------------------

resource "aws_iam_role" "windows" {
  name = "${var.environment}-windows-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })

  tags = {
    Name = "${var.environment}-windows-role"
  }
}

resource "aws_iam_role_policy" "windows_domain_secret" {
  name = "${var.environment}-windows-domain-secret"
  role = aws_iam_role.windows.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue"]
      Resource = var.domain_password_secret_arn
    }]
  })
}

resource "aws_iam_instance_profile" "windows" {
  name = "${var.environment}-windows-profile"
  role = aws_iam_role.windows.name

  tags = {
    Name = "${var.environment}-windows-profile"
  }
}

# --- Instances ------------------------------------------------------------------

resource "aws_instance" "domain_controller" {
  ami                  = var.windows_server_ami_id
  instance_type        = var.dc_instance_type
  key_name             = var.key_pair_name
  subnet_id            = var.private_subnet2_id
  private_ip           = var.domain_controller_ip
  iam_instance_profile = aws_iam_instance_profile.windows.name

  vpc_security_group_ids = [var.windows_sg_id]

  root_block_device {
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }

  user_data = templatefile("${path.module}/scripts/dc-setup.ps1", {
    domain_name   = var.domain_name
    netbios_name  = local.netbios_name
    secret_arn    = var.domain_password_secret_arn
    region        = var.aws_region
    dns_forwarder = var.vpc_dns_ip
    weak_username = var.vpn_username
    weak_password = var.dummy_password
  })
  user_data_replace_on_change = true

  tags = {
    Name = "${var.environment}-domain-controller"
    Role = "Domain-Controller"
  }

  depends_on = [aws_iam_role_policy.windows_domain_secret]
}

resource "aws_instance" "windows_client" {
  ami                  = var.windows_server_ami_id
  instance_type        = var.client_instance_type
  key_name             = var.key_pair_name
  subnet_id            = var.private_subnet2_id
  private_ip           = var.windows_client_ip
  iam_instance_profile = aws_iam_instance_profile.windows.name

  vpc_security_group_ids = [var.windows_sg_id]

  root_block_device {
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }

  user_data = templatefile("${path.module}/scripts/client-setup.ps1", {
    domain_name          = var.domain_name
    domain_controller_ip = var.domain_controller_ip
    secret_arn           = var.domain_password_secret_arn
    region               = var.aws_region
  })
  user_data_replace_on_change = true

  tags = {
    Name = "${var.environment}-windows-client"
    Role = "Domain-Member"
  }

  depends_on = [aws_iam_role_policy.windows_domain_secret]
}
