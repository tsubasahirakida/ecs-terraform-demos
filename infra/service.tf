resource "aws_ecs_cluster" "main" {
  name = var.project

  setting {
    name  = "containerInsights"
    value = "disabled"
  }
}

resource "aws_ecs_service" "app" {
  name            = "${var.project}-app"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.app.arn
  desired_count   = var.desired_count

  # 既定は EC2 なので、Fargate では必ず書く。
  launch_type      = "FARGATE"
  platform_version = "LATEST"

  enable_execute_command = true

  # 起動直後のタスクが、ALB のヘルスチェックに通る前に止められないようにする。
  health_check_grace_period_seconds = 30

  # 2つ動いている状態から、先に新しいタスクを足し、通ってから古いタスクを止める。
  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200

  deployment_configuration {
    strategy             = var.deployment_strategy
    bake_time_in_minutes = local.enable_blue_green ? var.bake_time_in_minutes : null
  }

  # Blue/Green でも使えるが、このデモでは試していないので、ローリング更新のときだけ付ける。
  dynamic "deployment_circuit_breaker" {
    for_each = local.enable_blue_green ? [] : [1]

    content {
      enable   = true
      rollback = true
    }
  }

  network_configuration {
    subnets         = aws_subnet.public[*].id
    security_groups = [aws_security_group.task.id]

    # パブリックサブネットに置くだけでは外へ出られない。
    # これがないと ECR からイメージを取得できない。
    assign_public_ip = true
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.blue.arn
    container_name   = local.container_name
    container_port   = local.container_port

    dynamic "advanced_configuration" {
      for_each = local.enable_blue_green ? [1] : []

      content {
        alternate_target_group_arn = aws_lb_target_group.green[0].arn
        production_listener_rule   = aws_lb_listener_rule.app.arn
        role_arn                   = aws_iam_role.ecs_infrastructure[0].arn
      }
    }
  }

  lifecycle {
    # 2回目以降のタスク定義は CI が登録する。
    # Terraform が古いリビジョンへ戻さないようにする。
    ignore_changes = [task_definition]
  }

  # タスクの起動に要るのに、上の設定からは参照していないもの。
  # 書かないと、権限が付く前にサービスが作られることがある。
  depends_on = [
    aws_lb_listener_rule.app,
    aws_iam_role_policy_attachment.execution,
    aws_iam_role_policy.execution_secrets,
    aws_iam_role_policy.task_exec,
    aws_iam_role_policy_attachment.ecs_infrastructure,
  ]
}
