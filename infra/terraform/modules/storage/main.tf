
# Volumen persistente para CloudMaint
resource "aws_ebs_volume" "data" {
  availability_zone = var.availability_zone

  size      = var.volume_size
  type      = "gp3"
  encrypted = true

  tags = {
    Name = "${var.project_name}-${var.environment}-data"
  }
}

# Asociar el volumen a la instancia EC2
resource "aws_volume_attachment" "data" {
  device_name = "/dev/sdf"

  volume_id   = aws_ebs_volume.data.id
  instance_id = var.instance_id
}
