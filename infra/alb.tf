resource "aws_lb" "main" {
  name               = var.project
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = aws_subnet.public[*].id
}

resource "aws_lb_target_group" "blue" {
  name     = "${var.project}-blue"
  vpc_id   = aws_vpc.main.id
  port     = local.container_port
  protocol = "HTTP"

  # Fargate のタスクは自分の ENI と IP アドレスを持つので、インスタンスではなく IP で登録する。
  target_type = "ip"

  # 既定の 300 秒だと、デモでタスクの入れ替えを待つ時間が長い。
  deregistration_delay = 30

  health_check {
    path                = "/healthz"
    interval            = 10
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 2
    matcher             = "200"
  }
}

locals {
  # アプリへ流すルールを付けるリスナー。HTTPS があればそちら。
  app_listener_arn = local.enable_https ? aws_lb_listener.https[0].arn : aws_lb_listener.http.arn
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.main.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = local.enable_https ? "redirect" : "fixed-response"

    dynamic "redirect" {
      for_each = local.enable_https ? [1] : []

      content {
        port        = "443"
        protocol    = "HTTPS"
        status_code = "HTTP_301"
      }
    }

    dynamic "fixed_response" {
      for_each = local.enable_https ? [] : [1]

      content {
        content_type = "text/plain"
        message_body = "not found"
        status_code  = "404"
      }
    }
  }
}

# アプリへの転送は、既定のアクションではなくルールに書く。
# Blue/Green では ECS がこのルールの重みを書き換えて切り替える。
resource "aws_lb_listener_rule" "app" {
  listener_arn = local.app_listener_arn
  priority     = 100

  condition {
    path_pattern {
      values = ["/*"]
    }
  }

  action {
    type = "forward"

    forward {
      target_group {
        arn    = aws_lb_target_group.blue.arn
        weight = 100
      }

      dynamic "target_group" {
        for_each = local.enable_blue_green ? [1] : []

        content {
          arn    = aws_lb_target_group.green[0].arn
          weight = 0
        }
      }
    }
  }

  lifecycle {
    # Blue/Green のデプロイで ECS が書き換えた重みを、Terraform が戻さないようにする。
    ignore_changes = [action]
  }
}
