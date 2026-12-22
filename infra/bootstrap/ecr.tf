# The registry lives here, not with the cluster, because the cluster is destroyed
# after every session. Git still names an image tag that must exist next time.

# One image holds the web server, worker and migrations; the command differs.
resource "aws_ecr_repository" "app" {
  name = "${var.project}/app"

  # Tags are commit SHAs. Immutable means a tag can never point at new content.
  image_tag_mutability = "IMMUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }
}

resource "aws_ecr_lifecycle_policy" "app" {
  repository = aws_ecr_repository.app.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep the 10 most recent images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 10
      }
      action = { type = "expire" }
    }]
  })
}
