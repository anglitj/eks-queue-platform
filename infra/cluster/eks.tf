module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "21.30.2"

  name               = var.project
  kubernetes_version = var.kubernetes_version

  # Never move to extended support, and its higher price, by accident.
  upgrade_policy = { support_type = "STANDARD" }

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  # --- Who can reach the API, and who can use it ---

  # kubectl comes in from one address. Nodes use the private endpoint, inside the VPC.
  endpoint_public_access       = true
  endpoint_public_access_cidrs = [var.admin_cidr]

  # Access is managed through AWS only, not through the older aws-auth ConfigMap.
  authentication_mode = "API"

  # Named explicitly. The module's shortcut grants access to "whoever runs Terraform",
  # so a plan from CI would try to replace you with the CI role.
  access_entries = {
    admin = {
      principal_arn = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:user/${var.admin_user_name}"
      policy_associations = {
        admin = {
          policy_arn   = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
          access_scope = { type = "cluster" }
        }
      }
    }
  }

  # --- Left out, because the cluster lives for hours ---

  # EKS already encrypts Kubernetes data with a key AWS owns. A key of our own would
  # leave one more KMS key waiting for deletion after every session.
  create_kms_key    = false
  encryption_config = null

  # Production should turn on at least the audit log.
  enabled_log_types           = []
  create_cloudwatch_log_group = false

  # Pods get AWS permissions through Pod Identity, the newer replacement for IRSA.
  enable_irsa = false

  # --- Add-ons: the parts every cluster needs ---

  # To see the versions for a Kubernetes release:
  # aws eks describe-addon-versions --kubernetes-version 1.36 --addon-name coredns
  addons = {
    # Gives pods their addresses. Nodes aren't Ready without it, so it goes first.
    vpc-cni = {
      addon_version  = "v1.23.3-eksbuild.2"
      before_compute = true
    }
    # Routes Service addresses to pods.
    kube-proxy = {
      addon_version  = "v1.36.0-eksbuild.71"
      before_compute = true
    }
    # Hands AWS credentials to pods. Used from Day 6.
    eks-pod-identity-agent = {
      addon_version  = "v1.4.1-eksbuild.3"
      before_compute = true
    }
    # DNS inside the cluster. It runs as ordinary pods, so it needs nodes first.
    coredns = {
      addon_version = "v1.14.7-eksbuild.42"
    }
  }

  # --- Nodes ---

  eks_managed_node_groups = {
    # The web pods and everything that runs the cluster. On-demand, so AWS won't reclaim it.
    system = {
      ami_type       = "AL2023_x86_64_STANDARD"
      instance_types = ["t3.large"]
      min_size       = 2
      max_size       = 3
      desired_size   = 2
    }

    # Only the queue workers. Spot is about half the price, but AWS can take a node back
    # with two minutes' notice. That is safe here: workers hand their job back on SIGTERM.
    workers = {
      ami_type      = "AL2023_x86_64_STANDARD"
      capacity_type = "SPOT"

      # Several types, so there is a choice when one runs out. No t3: it is built for short
      # bursts, and constant CPU work on it is billed extra.
      instance_types = ["m6a.large", "m6i.large", "m5a.large", "m5.large"]
      min_size       = 1
      max_size       = 3
      desired_size   = 1

      # The label lets worker pods choose these nodes. The taint keeps all others away.
      labels = { workload = "worker" }
      taints = {
        worker = {
          key    = "workload"
          value  = "worker"
          effect = "NO_SCHEDULE"
        }
      }
    }
  }
}
