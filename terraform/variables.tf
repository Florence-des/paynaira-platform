variable "aws_region" {
  description = "AWS region to deploy into"
  type        = string
  default     = "eu-west-1"
}

variable "environment" {
  description = "Environment name (dev, staging, prod) - used in naming/tagging"
  type        = string
  default     = "dev"
}

variable "project_name" {
  description = "Short name used to prefix resources"
  type        = string
  default     = "paynaira"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.20.0.0/16"
}

variable "container_port" {
  description = "Port the application container listens on"
  type        = number
  default     = 8080
}

variable "container_image" {
  description = "Full ECR image URI (overridden by GitHub Actions / -var at deploy time)"
  type        = string
  # Placeholder public image so the ECS task definition can register on
  # first `terraform apply`, before your own image exists in ECR yet.
  # It won't pass the app's /health check once running - that's expected
  # and gets replaced in Phase 2 of the README.
  default = "public.ecr.aws/nginx/nginx:latest"
}

variable "ecs_task_cpu" {
  description = "Fargate task CPU units (256 = .25 vCPU)"
  type        = string
  default     = "256"
}

variable "ecs_task_memory" {
  description = "Fargate task memory in MB"
  type        = string
  default     = "512"
}

variable "ecs_desired_count" {
  description = "Number of running tasks (containers) behind the load balancer"
  type        = number
  default     = 2 # 2+ for high availability across AZs
}

variable "db_instance_class" {
  description = "RDS instance size"
  type        = string
  default     = "db.t4g.micro" # cheapest ARM-based instance, fine for a demo/POC
}

variable "db_name" {
  description = "PostgreSQL database name"
  type        = string
  default     = "paymentsdb"
}

variable "db_username" {
  description = "Master username for RDS (password is auto-generated into Secrets Manager, never in tfvars)"
  type        = string
  default     = "pgadmin"
}
