
variable "aws_region" {
  description = "Region de AWS donde se desplegara CloudMaint"
  type        = string
  default     = "eu-south-2"
}

variable "project_name" {
  description = "Nombre del proyecto"
  type        = string
  default     = "cloudmaint"
}

variable "environment" {
  description = "Entorno de despliegue"
  type        = string
  default     = "lab"
}

variable "allowed_client_cidr" {
  description = "IP publica autorizada en formato CIDR /32"
  type        = string

  validation {
    condition = (
      can(cidrhost(var.allowed_client_cidr, 0)) &&
      endswith(var.allowed_client_cidr, "/32")
    )
    error_message = "Introduce una direccion IPv4 valida con mascara /32."
  }
}