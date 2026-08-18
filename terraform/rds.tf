############################################
# rds.tf
# WHY: This is the transactional datastore for payment records. It lives
# in private subnets (no public IP), encrypted at rest, with automated
# backups — all standard requirements for handling financial data.
############################################

resource "aws_db_subnet_group" "main" {
  name       = "${var.project_name}-db-subnet-group"
  subnet_ids = aws_subnet.private[*].id
  tags       = { Name = "${var.project_name}-db-subnet-group" }
}

resource "aws_db_instance" "postgres" {
  identifier     = "${var.project_name}-${var.environment}-db"
  engine         = "postgres"
  engine_version = "16" # major version only — AWS auto-selects the latest supported minor/patch, avoiding breakage when old patch versions get deprecated
  instance_class = var.db_instance_class

  allocated_storage     = 20
  max_allocated_storage = 100 # allows storage autoscaling instead of manual resizing
  storage_type          = "gp3"
  storage_encrypted     = true # encryption at rest - required for payment data

  db_name  = var.db_name
  username = var.db_username
  # LEARNING NOTE: password is generated in secrets.tf and referenced here
  # rather than the reverse, to avoid a circular dependency; Terraform
  # resolves this fine because both are in the same apply graph.
  password = random_password.db_password.result

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.rds.id]
  publicly_accessible    = false # never expose the DB directly to the internet

  multi_az                = true # Multi-AZ enabled for all environments - payment data requires automatic failover
  backup_retention_period = 7
  backup_window            = "03:00-04:00"
  maintenance_window        = "mon:04:30-mon:05:30"
  skip_final_snapshot      = var.environment != "prod"
  deletion_protection      = var.environment == "prod"

  enabled_cloudwatch_logs_exports = ["postgresql", "upgrade"]

  tags = { Name = "${var.project_name}-db" }
}
