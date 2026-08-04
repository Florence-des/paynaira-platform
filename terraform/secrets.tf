############################################
# secrets.tf
# WHY: Never put database passwords in Terraform variables, GitHub
# secrets that get echoed into logs, or environment variables baked into
# a container image. AWS Secrets Manager generates and stores the
# password, and both Terraform (for RDS) and the running ECS task
# (at container startup) fetch it securely via IAM — the password is
# never visible in code, state diffs (it's marked sensitive), or CI logs.
############################################

resource "random_password" "db_password" {
  length  = 24
  special = false # avoids characters that need URL/JDBC escaping
}

resource "aws_secretsmanager_secret" "db_credentials" {
  name        = "${var.project_name}/${var.environment}/db-credentials"
  description = "RDS PostgreSQL master credentials for ${var.project_name}"
}

resource "aws_secretsmanager_secret_version" "db_credentials" {
  secret_id = aws_secretsmanager_secret.db_credentials.id
  secret_string = jsonencode({
    username = var.db_username
    password = random_password.db_password.result
    engine   = "postgres"
    host     = aws_db_instance.postgres.address
    port     = 5432
    dbname   = var.db_name
  })
}
