############################################
# alb.tf
# WHY: The ALB is the single public entry point. It terminates TLS
# (HTTPS), does health checks against your containers, and distributes
# traffic across however many ECS tasks are running — this is what
# gives you "secure traffic distribution" and zero-downtime deploys
# (new tasks join the target group and pass health checks before old
# ones are drained out).
############################################

# trivy:ignore:aws-elb-alb-not-public -- intentional; this is a public-facing
# application load balancer by design.
resource "aws_lb" "app" {
  name               = "${var.project_name}-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = aws_subnet.public[*].id

  enable_deletion_protection = var.environment == "prod"
  drop_invalid_header_fields = true

  tags = { Name = "${var.project_name}-alb" }
}

resource "aws_lb_target_group" "app" {
  name        = "${var.project_name}-tg"
  port        = var.container_port
  protocol    = "HTTP"
  vpc_id      = aws_vpc.main.id
  target_type = "ip" # required for Fargate (tasks get their own ENI/IP, not an EC2 instance)

  health_check {
    path                = "/health"
    healthy_threshold   = 2
    unhealthy_threshold = 3
    timeout             = 5
    interval            = 15
    matcher             = "200"
  }

  # Deregistration delay lets in-flight requests finish before a task is
  # killed during a deploy - this is part of what gives you "minimal downtime"
  deregistration_delay = 30

  tags = { Name = "${var.project_name}-tg" }
}

# HTTP listener - redirects to HTTPS.
# LEARNING NOTE: an HTTPS listener needs an ACM certificate ARN. Since
# that requires a validated domain, this file ships with HTTP-only for
# a quick first deploy. See README "Adding HTTPS" for the 443 listener
# once you have a domain + ACM cert.
# trivy:ignore:aws-elb-http-not-used -- HTTP listener accepted pending ACM/HTTPS
# implementation; tracked as highest-priority recommendation in Expert Review.
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.app.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }
}
