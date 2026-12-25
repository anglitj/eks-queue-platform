# GitHub Actions signs in to AWS with short-lived tokens, not stored access keys.

# An account can hold only one OIDC provider per URL. This account already has
# GitHub's and other projects use it, so look it up instead of managing it.
data "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"
}

locals {
  # Which workflow runs may assume each role.
  ci_role_subjects = {
    plan   = "${var.github_subject_prefix}:pull_request"
    deploy = "${var.github_subject_prefix}:ref:refs/heads/main"
  }
}

# Trust policies: WHO may assume each role.
data "aws_iam_policy_document" "ci_trust" {
  for_each = local.ci_role_subjects

  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [data.aws_iam_openid_connect_provider.github.arn]
    }

    # The token was issued for AWS, not for some other service.
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    # The token came from this repository AND this kind of event. Without this,
    # any GitHub repository in the world could assume the role.
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = [each.value]
    }
  }
}

resource "aws_iam_role" "ci" {
  for_each = local.ci_role_subjects

  name                 = "${var.project}-ci-${each.key}"
  description          = "GitHub Actions ${each.key} role for ${var.project}"
  assume_role_policy   = data.aws_iam_policy_document.ci_trust[each.key].json
  max_session_duration = 3600
}

# Permission policies: WHAT each role may do.

# AWS's ReadOnlyAccess would also expose other projects' S3 objects in this
# shared account. This allow-list covers only what "terraform plan" must look up.
data "aws_iam_policy_document" "ci_plan" {
  statement {
    sid = "DescribeInfrastructure"
    actions = [
      "ec2:Describe*",
      "eks:Describe*",
      "eks:List*",
      "autoscaling:Describe*",
      "rds:Describe*",
      "rds:ListTagsForResource",
      "acm:DescribeCertificate",
      "acm:GetCertificate",
      "acm:ListCertificates",
      "acm:ListTagsForCertificate",
      "logs:DescribeLogGroups",
      "logs:ListTagsForResource",
      "kms:DescribeKey",
      "kms:GetKeyPolicy",
      "kms:GetKeyRotationStatus",
      "kms:ListAliases",
      "kms:ListResourceTags",
      "iam:GetRole",
      "iam:GetRolePolicy",
      "iam:GetPolicy",
      "iam:GetPolicyVersion",
      "iam:GetOpenIDConnectProvider",
      "iam:ListOpenIDConnectProviders",
      "iam:ListRolePolicies",
      "iam:ListAttachedRolePolicies",
      "iam:ListPolicyVersions",
    ]
    resources = ["*"] # most Describe and List actions cannot be limited further
  }

  # The EKS module looks up the newest node image here. AWS publishes these; they aren't ours.
  statement {
    sid       = "ReadNodeImageVersions"
    actions   = ["ssm:GetParameter"]
    resources = ["arn:aws:ssm:${var.region}::parameter/aws/service/eks/*"]
  }

  statement {
    sid       = "ListState"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.state.arn]
  }

  # Read only, so CI must plan with -lock=false: it cannot write the lock file.
  statement {
    sid       = "ReadState"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.state.arn}/*"]
  }
}

data "aws_iam_policy_document" "ci_deploy" {
  # Registry login has no resource-level permission.
  statement {
    sid       = "EcrLogin"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    sid = "PushAppImage"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:BatchGetImage",
      "ecr:CompleteLayerUpload",
      "ecr:DescribeImages",
      "ecr:GetDownloadUrlForLayer",
      "ecr:InitiateLayerUpload",
      "ecr:PutImage",
      "ecr:UploadLayerPart",
    ]
    resources = [aws_ecr_repository.app.arn]
  }
}

resource "aws_iam_role_policy" "ci_plan" {
  name   = "terraform-plan"
  role   = aws_iam_role.ci["plan"].id
  policy = data.aws_iam_policy_document.ci_plan.json
}

resource "aws_iam_role_policy" "ci_deploy" {
  name   = "ecr-push"
  role   = aws_iam_role.ci["deploy"].id
  policy = data.aws_iam_policy_document.ci_deploy.json
}
