output "state_bucket" {
  description = "S3 bucket for remote Terraform state."
  value       = aws_s3_bucket.state.id
}

output "ci_role_arns" {
  description = "Role ARNs to save as GitHub Actions repository variables."
  value       = { for name, role in aws_iam_role.ci : name => role.arn }
}

output "ecr_repository_url" {
  description = "Registry address for the app image."
  value       = aws_ecr_repository.app.repository_url
}
