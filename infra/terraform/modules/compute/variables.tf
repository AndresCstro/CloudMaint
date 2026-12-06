
variable "project_name" {
  type = string
}

variable "environment" {
  type = string
}

variable "public_subnet_id" {
  type = string
}

variable "security_group_id" {
  type = string
}

variable "instance_type" {
  description = "Tipo de instancia EC2 para CloudMaint"
  type        = string
  default     = "c7i-flex.large"
}
