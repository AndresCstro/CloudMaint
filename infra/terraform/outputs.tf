output "vpc_id" {
  value = module.network.vpc_id
}

output "public_subnet_id" {
  value = module.network.public_subnet_id
}

output "private_subnet_id" {
  value = module.network.private_subnet_id
}

output "security_group_id" {
  value = module.network.security_group_id
}

output "instance_id" {
  value = module.compute.instance_id
}

output "instance_public_ip" {
  value = module.compute.public_ip
}

output "instance_availability_zone" {
  value = module.compute.availability_zone
}

output "data_volume_id" {
  value = module.storage.volume_id
}
