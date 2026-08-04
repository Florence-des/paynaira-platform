############################################
# main.tf
# WHY THIS FILE EXISTS:
# Terraform needs to know (1) which cloud provider to talk to, and
# (2) where to store its "state" — the file that tracks what
# infrastructure already exists so it doesn't try to recreate it
# every time you run `terraform apply`.
#
# We use an S3 backend + DynamoDB lock table for state, which is the
# AWS-recommended way to run Terraform in a team/CI environment
# (local state files get lost or conflict when multiple people/CI
# pipelines apply changes).
############################################

terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # LEARNING NOTE: Before first use, you must create this S3 bucket
  # manually (chicken-and-egg problem: Terraform can't store its state
  # in a bucket that doesn't exist yet). See README Phase 0 for the
  # exact command. State locking is handled natively by S3 itself
  # (use_lockfile) - no separate DynamoDB table needed.
  backend "s3" {
    bucket       = "paynaira-tfstate"
    key          = "paynaira/terraform.tfstate"
    region       = "eu-west-1"
    use_lockfile = true
    encrypt      = true
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "secure-digital-payments-platform"
      ManagedBy   = "terraform"
      Environment = var.environment
    }
  }
}

# Data sources: pull dynamic info instead of hardcoding
data "aws_availability_zones" "available" {
  state = "available"
}

data "aws_caller_identity" "current" {}
