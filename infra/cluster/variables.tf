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
  description = "Cluster name, prefix for resource names, and the value of the Project tag."
  type        = string
  default     = "eks-queue-platform"
}

variable "hostname" {
  description = "Public name of the app. infra/bootstrap makes the certificate for it."
  type        = string
  default     = "eks-queue-platform.anglitj.com"
}

variable "kubernetes_version" {
  description = "EKS version. Keep it in standard support: extended support costs six times more."
  type        = string
  default     = "1.36"
}

variable "admin_user_name" {
  description = "IAM user that gets full access to the cluster."
  type        = string
  default     = "terraform-user"
}

variable "admin_cidr" {
  description = "The only addresses that can reach the Kubernetes API and the app. The Makefile sets your current IP."
  type        = string

  validation {
    condition     = can(cidrhost(var.admin_cidr, 0)) && !endswith(var.admin_cidr, "/0")
    error_message = "Must be a CIDR such as 203.0.113.7/32, and not open to everyone."
  }
}
