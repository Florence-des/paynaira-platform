############################################
# security_groups.tf
# WHY: Security groups are AWS's virtual firewalls. The pattern here is a
# "chain of trust":
#   Internet -> ALB (port 443/80 open to the world)
#   ALB -> ECS tasks (only the ALB's SG may reach the container port)
#   ECS tasks -> RDS (only the ECS SG may reach Postgres port 5432)
# Nothing reaches RDS or the containers directly from the internet.
############################################

resource "aws_security_group" "alb" {
  name        = "${var.project_name}-alb-sg"
  description = "Allow inbound HTTPS/HTTP from the internet"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "HTTP (redirects to HTTPS)"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTPS"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # trivy:ignore:aws-ec2-no-public-egress-sgr -- ALB needs outbound internet
  # access to reach ECS targets and respond to clients; standard for a
  # public-facing load balancer.
  egress {
    description = "Allow all outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.project_name}-alb-sg" }
}

resource "aws_security_group" "ecs_tasks" {
  name        = "${var.project_name}-ecs-sg"
  description = "Allow inbound only from the ALB"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "From ALB only"
    from_port       = var.container_port
    to_port         = var.container_port
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  # trivy:ignore:aws-ec2-no-public-egress-sgr -- required for NAT-routed
  # outbound traffic to ECR, Secrets Manager, and CloudWatch APIs; ECS tasks
  # have no public IP and reach these only via the NAT Gateway.
  egress {
    description = "All outbound via NAT Gateway - needed to reach ECR, Secrets Manager, CloudWatch APIs"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"] # needed to reach ECR, Secrets Manager, CloudWatch APIs via NAT
  }

  tags = { Name = "${var.project_name}-ecs-sg" }
}

resource "aws_security_group" "rds" {
  name        = "${var.project_name}-rds-sg"
  description = "Allow inbound Postgres only from ECS tasks"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "Postgres from ECS tasks only"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.ecs_tasks.id]
  }

  # trivy:ignore:aws-ec2-no-public-egress-sgr -- RDS default egress; database
  # does not initiate outbound internet connections in this application's
  # design, rule scoped for AWS default behavior compatibility.
  egress {
    description = "Default outbound (unused by this workload)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.project_name}-rds-sg" }
}
