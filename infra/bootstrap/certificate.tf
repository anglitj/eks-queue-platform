# The HTTPS certificate. It is free, and it lives here because proving that you own the name
# takes a manual DNS record. Created with the cluster, it would need that every session.
resource "aws_acm_certificate" "app" {
  domain_name       = var.hostname
  validation_method = "DNS"

  # If the name changes, get the new certificate before deleting the old one.
  lifecycle {
    create_before_destroy = true
  }
}
