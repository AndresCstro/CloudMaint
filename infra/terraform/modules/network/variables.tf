variable "project_name" {
  description = "Nombre del proyecto"
  type        = string
}

variable "environment" {
  description = "Entorno de despliegue"
  type        = string
}

variable "allowed_client_cidr" {
  description = "Direccion IPv4 autorizada para acceder a CloudMaint"
  type        = string
}