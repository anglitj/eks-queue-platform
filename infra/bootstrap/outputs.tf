output "state_bucket" {
  description = "S3 bucket for remote Terraform state."
  value       = aws_s3_bucket.state.id
}

output "ci_role_arns" {
  description = "Role ARNs to save as GitHub Actions repository variables."
  value       = { for name, role in aws_iam_role.ci : name => role.arn }
}

output "certificate_validation_record" {
  description = "Add this CNAME in Cloudflare once (DNS only). Leave it there: renewals need it."
  value = [for o in aws_acm_certificate.app.domain_validation_options : {
    name  = o.resource_record_name
    value = o.resource_record_value
  }]
}

output "ecr_repository_url" {
  description = "Registry address for the app image."
  value       = aws_ecr_repository.app.repository_url
}
