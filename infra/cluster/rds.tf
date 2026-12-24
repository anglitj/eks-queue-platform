# The database lives and dies with the cluster, so its data is lost at every "make down".

# The subnets it may use. RDS requires two zones, even for one instance.
resource "aws_db_subnet_group" "app" {
  name       = var.project
  subnet_ids = module.vpc.private_subnets
}

resource "aws_security_group" "database" {
  name        = "${var.project}-database"
  description = "Postgres, reachable only from the cluster nodes"
  vpc_id      = module.vpc.vpc_id
}

# The source is a security group, not an address range: whatever carries the node group's
# security group may connect, however many nodes there are. Pods share their node's group.
resource "aws_vpc_security_group_ingress_rule" "database_from_nodes" {
  security_group_id            = aws_security_group.database.id
  referenced_security_group_id = module.eks.node_security_group_id
  description                  = "Postgres from the nodes"
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}

resource "aws_db_instance" "app" {
  identifier     = var.project
  engine         = "postgres"
  engine_version = "18.7" # same major version as app/compose.yaml
  instance_class = "db.t4g.micro"

  allocated_storage = 20 # GB, the smallest gp3 volume
  storage_type      = "gp3"
  storage_encrypted = true

  db_name  = "app"
  username = "app"

  # AWS creates the password and keeps it in Secrets Manager, so it is never in Terraform
  # state. Production would also give the app its own, less powerful database user.
  manage_master_user_password = true

  db_subnet_group_name   = aws_db_subnet_group.app.name
  vpc_security_group_ids = [aws_security_group.database.id]
  publicly_accessible    = false

  # --- Only acceptable because the data is disposable. Production needs the opposite. ---
  multi_az                 = false
  backup_retention_period  = 0
  delete_automated_backups = true
  skip_final_snapshot      = true
  deletion_protection      = false

  # Keep the pinned version. Otherwise AWS may upgrade it, and Terraform would see a change.
  auto_minor_version_upgrade = false
  apply_immediately          = true
}
