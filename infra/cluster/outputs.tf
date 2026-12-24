output "cluster_name" {
  description = "Name to use with aws eks commands."
  value       = module.eks.cluster_name
}

output "vpc_id" {
  description = "The VPC that holds the cluster."
  value       = module.vpc.vpc_id
}

output "database_host" {
  description = "Private address of the database. Only resolves to something useful inside the VPC."
  value       = aws_db_instance.app.address
}

output "database_secret_arn" {
  description = "Secrets Manager secret with the database username and password."
  value       = aws_db_instance.app.master_user_secret[0].secret_arn
}
