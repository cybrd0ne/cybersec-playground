# Juice Shop module: OWASP Juice Shop (intentionally vulnerable) in Docker on
# Amazon Linux 2023, in private subnet 1 behind pfSense.

resource "aws_instance" "juiceshop" {
  ami           = var.amazon_linux_ami_id
  instance_type = var.instance_type
  key_name      = var.key_pair_name
  subnet_id     = var.private_subnet1_id
  private_ip    = var.private_ip

  vpc_security_group_ids = [var.juiceshop_sg_id]

  # The AMI's snapshot is 8 GiB; the image needs room on top of it.
  root_block_device {
    volume_size           = 16
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }

  metadata_options {
    http_tokens = "required"
  }

  user_data = templatefile("${path.module}/scripts/juiceshop-setup.sh", {
    image = var.juiceshop_image
  })
  user_data_replace_on_change = true

  tags = {
    Name = "${var.environment}-juiceshop"
    Role = "Vulnerable-Web-App"
  }
}
