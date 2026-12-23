# Nodes sit in private subnets with no public address. Only load balancers and the NAT
# gateway are in the public ones.
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "6.9.0" # the lock file covers providers, not modules, so pin exactly

  name = var.project
  cidr = "10.0.0.0/16"

  # EKS requires at least two zones.
  azs = ["${var.region}a", "${var.region}b"]

  # Every pod gets its own VPC address, so the private subnets are large (4,096 each).
  private_subnets = ["10.0.0.0/20", "10.0.16.0/20"]
  public_subnets  = ["10.0.100.0/24", "10.0.101.0/24"]

  # The nodes' way out, for example to download images. One is cheaper, but if its zone
  # fails, both zones lose internet access. Production would use one per zone.
  enable_nat_gateway = true
  single_nat_gateway = true

  # The AWS Load Balancer Controller (Day 6) finds its subnets by these tags.
  public_subnet_tags  = { "kubernetes.io/role/elb" = "1" }
  private_subnet_tags = { "kubernetes.io/role/internal-elb" = "1" }
}
