output "alb_dns_name" {
  description = "Public URL to access the application"
  value       = aws_lb.app.dns_name
}

output "ecr_repository_url" {
  description = "Push Docker images here"
  value       = aws_ecr_repository.app.repository_url
}

output "ecs_cluster_name" {
  value = aws_ecs_cluster.main.name
}

output "ecs_service_name" {
  value = aws_ecs_service.app.name
}

output "rds_endpoint" {
  description = "RDS connection endpoint (credentials are in Secrets Manager, not here)"
  value       = aws_db_instance.postgres.address
}

output "secrets_manager_secret_arn" {
  value = aws_secretsmanager_secret.db_credentials.arn
}

output "github_actions_role_arn" {
  description = "Put this in your GitHub Actions workflow / repo variables"
  value       = aws_iam_role.github_actions.arn
}

output "cloudwatch_dashboard_url" {
  value = "https://${var.aws_region}.console.aws.amazon.com/cloudwatch/home?region=${var.aws_region}#dashboards:name=${aws_cloudwatch_dashboard.main.dashboard_name}"
}
