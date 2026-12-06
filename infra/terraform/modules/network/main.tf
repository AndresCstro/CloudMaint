# VPC principal de CloudMaint
resource "aws_vpc" "main" {
  cidr_block           = "10.20.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "${var.project_name}-${var.environment}-vpc"
  }
}

# Subred publica
resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "10.20.1.0/24"
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.project_name}-public-subnet"
  }
}

# Subred privada
resource "aws_subnet" "private" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "10.20.2.0/24"
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.project_name}-private-subnet"
  }
}

# Puerta de enlace a Internet
resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.project_name}-igw"
  }
}

# Tabla de rutas publica
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.project_name}-public-rt"
  }
}

# Ruta hacia Internet
resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.main.id
}

# Asociacion de la subred publica
resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

# Tabla de rutas privada, sin ruta a Internet
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.project_name}-private-rt"
  }
}

resource "aws_route_table_association" "private" {
  subnet_id      = aws_subnet.private.id
  route_table_id = aws_route_table.private.id
}

# Grupo de seguridad para la instancia CloudMaint
resource "aws_security_group" "cloudmaint" {
  name_prefix = "${var.project_name}-sg-"
  description = "Acceso restringido a CloudMaint"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "${var.project_name}-sg"
  }
}

# Permitir acceso al frontend solo desde nuestra IP
resource "aws_vpc_security_group_ingress_rule" "web" {
  security_group_id = aws_security_group.cloudmaint.id

  cidr_ipv4   = var.allowed_client_cidr
  from_port   = 8082
  to_port     = 8082
  ip_protocol = "tcp"

  description = "Acceso web autorizado a CloudMaint"
}

# Permitir trafico saliente
resource "aws_vpc_security_group_egress_rule" "outbound" {
  security_group_id = aws_security_group.cloudmaint.id

  cidr_ipv4   = "0.0.0.0/0"
  ip_protocol = "-1"

  description = "Trafico saliente"
}