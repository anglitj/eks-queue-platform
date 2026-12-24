variable "aws_profile" {
  description = "Named AWS CLI profile. Set explicitly so the default profile is never used."
  type        = string
  default     = "jemora"
}

variable "region" {
  description = "AWS region for all resources."
  type        = string
  default     = "ap-southeast-1"
}

variable "project" {
  description = "Prefix for resource names, and the value of the Project tag."
  type        = string
  default     = "eks-queue-platform"
}

variable "hostname" {
  description = "Public name of the app. infra/cluster uses the same one."
  type        = string
  default     = "eks-queue-platform.anglitj.com"
}

variable "github_subject_prefix" {
  description = <<-EOT
    Start of the "sub" claim in this repository's GitHub OIDC tokens. Repositories
    created after 15 July 2026 include numeric owner and repository IDs. Look it up:
    gh api repos/OWNER/REPO/actions/oidc/customization/sub --jq .sub_claim_prefix
  EOT
  type        = string
  default     = "repo:anglitj@142798786/eks-queue-platform@1506361715"

  validation {
    condition     = can(regex("^repo:[^/*]+/[^:*]+$", var.github_subject_prefix))
    error_message = "Must look like repo:OWNER@ID/REPO@ID, with no wildcards."
  }
}

variable "budget_email" {
  description = "Address for budget alerts. Set it in terraform.tfvars, which Git ignores."
  type        = string
}

variable "budget_limit_usd" {
  description = "Monthly limit in US dollars for the whole AWS account, not just this project."
  type        = number
  default     = 50
}
