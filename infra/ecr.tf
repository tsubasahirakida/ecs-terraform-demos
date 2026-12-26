resource "aws_ecr_repository" "app" {
  name = "${var.project}-app"

  # 同じタグを別の中身で上書きできないようにする。
  image_tag_mutability = "IMMUTABLE"

  # デモなので、イメージが残っていても destroy で消せるようにする。
  force_delete = true

  image_scanning_configuration {
    scan_on_push = true
  }
}

resource "aws_ecr_lifecycle_policy" "app" {
  repository = aws_ecr_repository.app.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Keep the last 10 images"
        selection = {
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = 10
        }
        action = {
          type = "expire"
        }
      }
    ]
  })
}
