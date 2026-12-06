
output "volume_id" {
  description = "ID del volumen EBS de datos"
  value       = aws_ebs_volume.data.id
}
