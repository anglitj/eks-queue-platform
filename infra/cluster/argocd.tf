# Terraform installs Argo CD and one Application, "root". Root points at gitops/ in this
# repository, and Argo CD installs everything else from there.

locals {
  account_id = data.aws_caller_identity.current.account_id
}

# Made by infra/bootstrap. Fails here if the certificate hasn't been validated yet.
data "aws_acm_certificate" "app" {
  domain      = var.hostname
  statuses    = ["ISSUED"]
  most_recent = true
}

# --- AWS permissions for pods ---
# Pod Identity ties an IAM role to one service account in one namespace. No keys are stored.

module "load_balancer_controller_identity" {
  source  = "terraform-aws-modules/eks-pod-identity/aws"
  version = "2.12.0"

  name                            = "${var.project}-lb-controller"
  attach_aws_lb_controller_policy = true

  associations = {
    this = {
      cluster_name    = module.eks.cluster_name
      namespace       = "kube-system"
      service_account = "aws-load-balancer-controller"
    }
  }
}

module "external_secrets_identity" {
  source  = "terraform-aws-modules/eks-pod-identity/aws"
  version = "2.12.0"

  name                           = "${var.project}-external-secrets"
  attach_external_secrets_policy = true

  # It can read the values of this one secret only.
  external_secrets_secrets_manager_arns = [aws_db_instance.app.master_user_secret[0].secret_arn]
  # That secret uses AWS's own key, which needs no KMS permission. The default allows every key.
  external_secrets_kms_decrypt_all_keys = false

  associations = {
    this = {
      cluster_name    = module.eks.cluster_name
      namespace       = "external-secrets"
      service_account = "external-secrets"
    }
  }
}

# --- Argo CD ---

resource "helm_release" "argocd" {
  name             = "argocd"
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = "10.20.13" # Argo CD 3.6.7, same as the CLI in scripts/install-tools.sh
  namespace        = "argocd"
  create_namespace = true
  timeout          = 600

  values = [yamlencode({
    # Not used here: single sign-on, messages, and generated Applications.
    dex            = { enabled = false }
    notifications  = { enabled = false }
    applicationSet = { replicas = 0 }

    configs = {
      cm = {
        # Lets sync waves wait until an Application is healthy. Argo CD leaves this out by
        # default, and then the app would be installed before the add-ons it needs.
        "resource.customizations.health.argoproj.io_Application" = <<-EOT
          hs = {}
          hs.status = "Progressing"
          hs.message = ""
          if obj.status ~= nil then
            if obj.status.health ~= nil then
              hs.status = obj.status.health.status
              if obj.status.health.message ~= nil then
                hs.message = obj.status.health.message
              end
            end
          end
          return hs
        EOT
      }
    }
  })]

  # The whole module: the nodes and DNS must exist first, and outlive this on destroy.
  depends_on = [module.eks]
}

resource "helm_release" "root" {
  name       = "root"
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argocd-apps" # only a wrapper, so that Terraform can create an Application
  version    = "2.0.10"
  namespace  = helm_release.argocd.namespace

  values = [yamlencode({
    applications = {
      root = {
        namespace = helm_release.argocd.namespace
        project   = "default"
        source = {
          repoURL        = "https://github.com/anglitj/eks-queue-platform.git"
          path           = "gitops"
          targetRevision = "main"
          helm = {
            # What Git can't know, because it is new for every cluster. No passwords.
            valuesObject = {
              cluster = {
                name              = module.eks.cluster_name
                region            = var.region
                vpcId             = module.vpc.vpc_id
                imageRepository   = "${local.account_id}.dkr.ecr.${var.region}.amazonaws.com/${var.project}/app"
                databaseHost      = aws_db_instance.app.address
                databaseSecretArn = aws_db_instance.app.master_user_secret[0].secret_arn
                hostname          = var.hostname
                certificateArn    = data.aws_acm_certificate.app.arn
                allowedCidr       = var.admin_cidr
              }
            }
          }
        }
        destination = {
          server    = "https://kubernetes.default.svc"
          namespace = helm_release.argocd.namespace
        }
        syncPolicy = {
          automated = { prune = true, selfHeal = true }
          retry     = { limit = 10, backoff = { duration = "10s", factor = 2, maxDuration = "2m" } }
        }
      }
    }
  })]

  # The add-ons need their permissions as soon as they start.
  depends_on = [module.load_balancer_controller_identity, module.external_secrets_identity]
}
