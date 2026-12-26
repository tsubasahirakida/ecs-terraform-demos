resource "aws_cloudwatch_log_group" "app" {
  name              = "/ecs/${var.project}"
  retention_in_days = 14
}

resource "aws_ecs_task_definition" "app" {
  family = "${var.project}-app"

  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"

  # Fargate の最小の組み合わせ。0.25 vCPU と 512 MiB。
  cpu    = 256
  memory = 512

  execution_role_arn = aws_iam_role.execution.arn
  task_role_arn      = aws_iam_role.task.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "ARM64"
  }

  container_definitions = jsonencode([
    {
      name      = local.container_name
      image     = "${aws_ecr_repository.app.repository_url}:${var.image_tag}"
      essential = true

      portMappings = [
        {
          containerPort = local.container_port
          protocol      = "tcp"
        }
      ]

      environment = [
        {
          name  = "FAIL_HEALTHCHECK"
          value = "false"
        }
      ]

      secrets = [
        {
          name      = "APP_MESSAGE"
          valueFrom = aws_ssm_parameter.app_message.arn
        }
      ]

      # Dockerfile の HEALTHCHECK は ECS では使われない。ここに書いたものだけが有効。
      healthCheck = {
        command     = ["CMD-SHELL", "wget -q -O /dev/null http://localhost:${local.container_port}/healthz || exit 1"]
        interval    = 10
        timeout     = 5
        retries     = 3
        startPeriod = 10
      }

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.app.name
          "awslogs-region"        = var.region
          "awslogs-stream-prefix" = "app"
        }
      }

      # ECS Exec で残った子プロセスを回収するため。
      linuxParameters = {
        initProcessEnabled = true
      }
    }
  ])
}
