terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  # State lives in the bucket that infra/bootstrap created. The bucket name contains the
  # AWS account ID, so it comes from backend.hcl, which Git ignores.
  backend "s3" {
    key          = "cluster/terraform.tfstate"
    region       = "ap-southeast-1"
    use_lockfile = true # stops two runs writing at once
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75" # any 6.x from 6.75; .terraform.lock.hcl pins the exact one
    }
  }
}

provider "aws" {
  region  = var.region
  profile = var.aws_profile

  default_tags {
    tags = {
      Project   = var.project
      ManagedBy = "terraform"
      Stack     = "cluster" # scripts/check-leftovers.sh searches for this
    }
  }
}

data "aws_caller_identity" "current" {}
