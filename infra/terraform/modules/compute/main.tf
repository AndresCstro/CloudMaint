# Imagen oficial de Amazon Linux 2023
data "aws_ssm_parameter" "amazon_linux" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

# Rol IAM asumido por EC2
resource "aws_iam_role" "ec2_role" {
  name = "${var.project_name}-${var.environment}-ec2-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = "sts:AssumeRole"
      Principal = {
        Service = "ec2.amazonaws.com"
      }
    }]
  })
}

# Permisos para administrar la instancia mediante SSM
resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.ec2_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "ec2" {
  name = "${var.project_name}-${var.environment}-instance-profile"
  role = aws_iam_role.ec2_role.name
}

# Instancia principal de CloudMaint
resource "aws_instance" "cloudmaint" {
  ami           = data.aws_ssm_parameter.amazon_linux.value
  instance_type = var.instance_type

  subnet_id              = var.public_subnet_id
  vpc_security_group_ids = [var.security_group_id]

  associate_public_ip_address = true
  iam_instance_profile        = aws_iam_instance_profile.ec2.name

  # Exigir IMDSv2
  metadata_options {
    http_tokens = "required"
  }

  # Disco del sistema
  root_block_device {
    volume_size           = 20
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }


  # Instalacion inicial de Docker y Docker Compose
  user_data = <<-EOF
    #!/bin/bash
    set -euxo pipefail

    dnf install -y docker git curl
    systemctl enable --now docker
    usermod -aG docker ec2-user

    # Instalar Docker Compose como plugin
    mkdir -p /usr/local/lib/docker/cli-plugins
    curl -fSL --retry 3 https://github.com/docker/compose/releases/download/v5.6.0/docker-compose-linux-x86_64 -o /usr/local/lib/docker/cli-plugins/docker-compose
    chmod +x /usr/local/lib/docker/cli-plugins/docker-compose

    # Preparar directorio del proyecto
    install -d -o ec2-user -g ec2-user /opt/cloudmaint

    docker --version
    docker compose version
  EOF

  # Conservar la instancia existente durante cambios
  # posteriores del script de inicializacion.
  lifecycle {
    ignore_changes = [
      user_data,
      associate_public_ip_address
    ]
  }


  depends_on = [
    aws_iam_role_policy_attachment.ssm
  ]

  tags = {
    Name = "${var.project_name}-${var.environment}-ec2"
  }
}
