
variable "project_name" {
  type = string
}

variable "environment" {
  type = string
}

variable "availability_zone" {
  type = string
}

variable "instance_id" {
  type = string
}

variable "volume_size" {
  type    = number
  default = 10
}
