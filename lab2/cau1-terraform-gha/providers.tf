terraform {
  required_version = ">= 1.5.0"

  backend "s3" {
    bucket = "nt548-lab2-tfstate-620306387033"
    key    = "lab2/cau1/terraform.tfstate"
    region = "ap-southeast-1"
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}
