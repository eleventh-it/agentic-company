terraform {
  backend "s3" {
    bucket  = "eleventh-terraform-state-bucket"
    region  = "eu-west-1"
    encrypt = true
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
  required_version = ">= 1.2.0"
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project     = "agentic-company"
      Environment = var.environment
      ManagedBy   = "terraform"
    }
  }
}
