############################################
# ecr.tf
# WHY: ECR (Elastic Container Registry) is where your Docker images live.
# GitHub Actions will build the image and push it here; ECS Fargate pulls
# from here to run containers. Think of it as "Docker Hub, but private
# and inside your AWS account with IAM-based access control."
############################################

resource "aws_ecr_repository" "app" {
  name                 = "${var.project_name}-app"
  image_tag_mutability = "IMMUTABLE" # prevents accidentally overwriting a tag like "latest"

  image_scanning_configuration {
    scan_on_push = true # automatic vulnerability scanning - important for a payments app
  }

  encryption_configuration {
    encryption_type = "KMS"
  }

  tags = { Name = "${var.project_name}-ecr" }
}

# Keep only the last 10 images to control storage cost
resource "aws_ecr_lifecycle_policy" "app" {
  repository = aws_ecr_repository.app.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep last 10 images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 10
      }
      action = { type = "expire" }
    }]
  })
}
