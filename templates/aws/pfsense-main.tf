# pfSense module: the firewall, the OpenVPN server and everything a VPN client
# needs. Terraform generates the PKI, the tls-auth key and the passwords;
# one provisioner applies them to pfSense over SSH (scripts/pfsense-config.php)
# and fails the apply unless OpenVPN is listening afterwards. The client
# profile is written next to the Terraform files and removed on destroy. It
# holds everything a client needs (CA, client certificate and key, tls-auth
# key, username and password): mode 600, ignored by git.

locals {
  wan_ip  = cidrhost(var.public_subnet_cidr, 10)
  lan1_ip = cidrhost(var.private_subnet1_cidr, 10)
  lan2_ip = cidrhost(var.private_subnet2_cidr, 10)

  server_cn = "${var.environment}-openvpn-server"

  # OpenVPN static key (tls-auth): 2048 bits as 16 lines of 32 hex digits.
  tls_auth_key = join("\n", concat(
    ["-----BEGIN OpenVPN Static key V1-----"],
    [for i in range(16) : substr(random_id.tls_auth.hex, i * 32, 32)],
    ["-----END OpenVPN Static key V1-----", ""]
  ))
}

# --- PKI and secrets -----------------------------------------------------------

resource "tls_private_key" "vpn_ca" {
  algorithm = "RSA"
  rsa_bits  = 2048
}

resource "tls_self_signed_cert" "vpn_ca" {
  private_key_pem       = tls_private_key.vpn_ca.private_key_pem
  is_ca_certificate     = true
  validity_period_hours = 24 * 365 * 5
  allowed_uses          = ["cert_signing", "crl_signing", "digital_signature"]

  subject {
    common_name  = "${var.environment} VPN CA"
    organization = "Cybersecurity Lab"
  }
}

resource "tls_private_key" "vpn_server" {
  algorithm = "RSA"
  rsa_bits  = 2048
}

resource "tls_cert_request" "vpn_server" {
  private_key_pem = tls_private_key.vpn_server.private_key_pem

  subject {
    common_name  = local.server_cn
    organization = "Cybersecurity Lab"
  }
}

resource "tls_locally_signed_cert" "vpn_server" {
  cert_request_pem      = tls_cert_request.vpn_server.cert_request_pem
  ca_private_key_pem    = tls_private_key.vpn_ca.private_key_pem
  ca_cert_pem           = tls_self_signed_cert.vpn_ca.cert_pem
  validity_period_hours = 24 * 365 * 2
  allowed_uses          = ["digital_signature", "key_encipherment", "server_auth"]
}

# The VPN client's certificate: the server requires it as well as the
# username and password (mode server_tls_user).
resource "tls_private_key" "vpn_client" {
  algorithm = "RSA"
  rsa_bits  = 2048
}

resource "tls_cert_request" "vpn_client" {
  private_key_pem = tls_private_key.vpn_client.private_key_pem

  subject {
    common_name  = var.vpn_username
    organization = "Cybersecurity Lab"
  }
}

resource "tls_locally_signed_cert" "vpn_client" {
  cert_request_pem      = tls_cert_request.vpn_client.cert_request_pem
  ca_private_key_pem    = tls_private_key.vpn_ca.private_key_pem
  ca_cert_pem           = tls_self_signed_cert.vpn_ca.cert_pem
  validity_period_hours = 24 * 365 * 2
  allowed_uses          = ["digital_signature", "key_encipherment", "client_auth"]
}

resource "random_id" "tls_auth" {
  byte_length = 256
}

resource "random_password" "vpn_user" {
  length           = 20
  special          = true
  override_special = "-_.+="
}

resource "random_password" "pfsense_admin" {
  length           = 20
  special          = true
  override_special = "-_.+="
}

# The credentials a person needs, in one place; deleted at once on destroy.
resource "aws_secretsmanager_secret" "lab_credentials" {
  name                    = "${var.environment}-lab-credentials"
  description             = "VPN user and pfSense admin credentials of the lab"
  recovery_window_in_days = 0

  tags = {
    Name      = "${var.environment}-lab-credentials"
    Component = "pfSense"
  }
}

resource "aws_secretsmanager_secret_version" "lab_credentials" {
  secret_id = aws_secretsmanager_secret.lab_credentials.id
  secret_string = jsonencode({
    vpn_username           = var.vpn_username
    vpn_password           = random_password.vpn_user.result
    pfsense_admin_username = "admin"
    pfsense_admin_password = random_password.pfsense_admin.result
  })
}

# --- Network interfaces and address ------------------------------------------

resource "aws_network_interface" "pfsense_wan" {
  subnet_id         = var.public_subnet_id
  private_ips       = [local.wan_ip]
  security_groups   = [var.pfsense_sg_id]
  source_dest_check = false

  tags = {
    Name = "${var.environment}-pfsense-wan-eni"
  }
}

resource "aws_network_interface" "pfsense_lan1" {
  subnet_id         = var.private_subnet1_id
  private_ips       = [local.lan1_ip]
  security_groups   = [var.pfsense_sg_id]
  source_dest_check = false

  tags = {
    Name = "${var.environment}-pfsense-lan1-eni"
  }
}

resource "aws_network_interface" "pfsense_lan2" {
  subnet_id         = var.private_subnet2_id
  private_ips       = [local.lan2_ip]
  security_groups   = [var.pfsense_sg_id]
  source_dest_check = false

  tags = {
    Name = "${var.environment}-pfsense-lan2-eni"
  }
}

resource "aws_eip" "pfsense" {
  domain = "vpc"

  tags = {
    Name = "${var.environment}-pfsense-eip"
  }
}

resource "aws_eip_association" "pfsense" {
  network_interface_id = aws_network_interface.pfsense_wan.id
  allocation_id        = aws_eip.pfsense.id
}

# --- Instance ----------------------------------------------------------------

resource "aws_instance" "pfsense" {
  ami           = var.pfsense_ami_id
  instance_type = var.instance_type
  key_name      = var.key_pair_name

  network_interface {
    network_interface_id = aws_network_interface.pfsense_wan.id
    device_index         = 0
  }

  network_interface {
    network_interface_id = aws_network_interface.pfsense_lan1.id
    device_index         = 1
  }

  network_interface {
    network_interface_id = aws_network_interface.pfsense_lan2.id
    device_index         = 2
  }

  # Netgate's AWS image reads key=value user data: mgmtnet makes it create
  # its own WAN rules for SSH and HTTPS from the management network.
  user_data                   = "mgmtnet=${var.management_cidr}"
  user_data_replace_on_change = true

  root_block_device {
    volume_type           = "gp3"
    volume_size           = 20
    encrypted             = true
    delete_on_termination = true

    tags = {
      Name = "${var.environment}-pfsense-root-volume"
    }
  }

  tags = {
    Name = "${var.environment}-pfsense"
    Role = "Firewall-VPN"
  }
}

# The private subnets reach the internet, and VPN clients, through pfSense.
resource "aws_route" "private1_default" {
  route_table_id         = var.private1_route_table_id
  destination_cidr_block = "0.0.0.0/0"
  network_interface_id   = aws_network_interface.pfsense_lan1.id
}

resource "aws_route" "private2_default" {
  route_table_id         = var.private2_route_table_id
  destination_cidr_block = "0.0.0.0/0"
  network_interface_id   = aws_network_interface.pfsense_lan2.id
}

# --- Configuration over SSH ---------------------------------------------------

locals {
  config_php = templatefile("${path.module}/scripts/pfsense-config.php", {
    lan1_ip         = local.lan1_ip
    lan1_bits       = split("/", var.private_subnet1_cidr)[1]
    lan2_ip         = local.lan2_ip
    lan2_bits       = split("/", var.private_subnet2_cidr)[1]
    management_cidr = var.management_cidr
    vpn_port        = var.vpn_port
    vpn_protocol    = upper(var.vpn_protocol)
    vpn_cidr        = var.vpn_cidr
    local_networks  = "${var.private_subnet1_cidr},${var.private_subnet2_cidr}"
    dns_domain      = var.domain_name
    dns_server1     = var.domain_controller_ip
    dns_server2     = local.lan1_ip
    ca_crt_b64      = base64encode(tls_self_signed_cert.vpn_ca.cert_pem)
    server_crt_b64  = base64encode(tls_locally_signed_cert.vpn_server.cert_pem)
    server_key_b64  = base64encode(tls_private_key.vpn_server.private_key_pem)
    tls_key_b64     = base64encode(local.tls_auth_key)
    vpn_user_b64    = base64encode(var.vpn_username)
    vpn_pass_b64    = base64encode(random_password.vpn_user.result)
    admin_pass_b64  = base64encode(random_password.pfsense_admin.result)
  })
}

# Wait for pfSense to boot (its console log), then for SSH; fail within about
# 90 seconds of boot, with the reason, instead of letting the provisioner
# below retry silently until its timeout.
resource "terraform_data" "pfsense_ready" {
  triggers_replace = [aws_instance.pfsense.id]

  provisioner "local-exec" {
    command = "bash '${path.module}/scripts/wait-for-ssh.sh'"
    environment = {
      INSTANCE_ID     = aws_instance.pfsense.id
      HOST            = aws_eip.pfsense.public_ip
      REGION          = var.aws_region
      KEY_FILE        = var.ssh_private_key_path
      MANAGEMENT_CIDR = var.management_cidr
    }
  }

  depends_on = [aws_eip_association.pfsense]
}

resource "terraform_data" "pfsense_config" {
  # Runs again when the instance is replaced or the configuration changes.
  triggers_replace = [aws_instance.pfsense.id, sha256(local.config_php)]

  # SSH already answered in pfsense_ready: a short timeout is enough.
  connection {
    type        = "ssh"
    host        = aws_eip.pfsense.public_ip
    user        = "admin"
    private_key = var.ssh_private_key_pem
    timeout     = "3m"
  }

  provisioner "file" {
    content     = local.config_php
    destination = "/tmp/lab-config.php"
  }

  provisioner "remote-exec" {
    inline = [
      "i=0; while [ -f /var/run/booting ] && [ $i -lt 120 ]; do sleep 5; i=$((i+1)); done",
      "if [ -x /usr/local/bin/php ]; then php=/usr/local/bin/php; else php='/usr/local/bin/php-cgi -q'; fi",
      "$php -f /tmp/lab-config.php; rc=$?; rm -f /tmp/lab-config.php; [ $rc -eq 0 ] || exit $rc",
      "i=0; until sockstat -4l | grep -q ':${var.vpn_port} '; do i=$((i+1)); [ $i -lt 24 ] || { echo 'lab-config: OpenVPN is not listening on port ${var.vpn_port}' >&2; exit 1; }; sleep 5; done",
      "echo 'lab-config: OpenVPN is listening on port ${var.vpn_port}'",
    ]
  }

  depends_on = [terraform_data.pfsense_ready]
}

# --- Client profile ----------------------------------------------------------

resource "local_sensitive_file" "vpn_profile" {
  filename        = "${var.output_dir}/${var.environment}-vpn.ovpn"
  file_permission = "0600"
  content = templatefile("${path.module}/scripts/openvpn-client.ovpn", {
    environment  = var.environment
    remote       = aws_eip.pfsense.public_ip
    port         = var.vpn_port
    proto        = "${var.vpn_protocol}4"
    server_cn    = local.server_cn
    ca_pem       = tls_self_signed_cert.vpn_ca.cert_pem
    tls_auth_key = local.tls_auth_key
    client_cert  = tls_locally_signed_cert.vpn_client.cert_pem
    client_key   = tls_private_key.vpn_client.private_key_pem
    vpn_username = var.vpn_username
    vpn_password = random_password.vpn_user.result
  })

  depends_on = [terraform_data.pfsense_config]
}
