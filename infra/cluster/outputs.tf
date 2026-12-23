output "cluster_name" {
  description = "Name to use with aws eks commands."
  value       = module.eks.cluster_name
}

output "vpc_id" {
  description = "The VPC that holds the cluster."
  value       = module.vpc.vpc_id
}
