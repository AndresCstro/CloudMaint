
output "instance_id" {
  description = "Identificador de la instancia EC2"
  value       = aws_instance.cloudmaint.id
}

output "public_ip" {
  description = "Direccion IPv4 publica de EC2"
  value       = aws_instance.cloudmaint.public_ip
}

output "availability_zone" {
  description = "Zona de disponibilidad de EC2"
  value       = aws_instance.cloudmaint.availability_zone
}
