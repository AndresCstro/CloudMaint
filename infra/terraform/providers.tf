
terraform {
  required_version = ">= 1.10.0, < 2.0.0"

  cloud {
    organization = "cloudmaint-ugr"

    workspaces {
      name = "cloudmaint-lab"
    }
  }
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "CloudMaint"
      Environment = "lab"
      ManagedBy   = "Terraform"
    }
  }
}
