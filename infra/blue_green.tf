# deployment_strategy = "BLUE_GREEN" のときだけ作るもの。

resource "aws_lb_target_group" "green" {
  count = local.enable_blue_green ? 1 : 0

  name                 = "${var.project}-green"
  vpc_id               = aws_vpc.main.id
  port                 = local.container_port
  protocol             = "HTTP"
  target_type          = "ip"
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

data "aws_iam_policy_document" "ecs_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ecs.amazonaws.com"]
    }
  }
}

# ECS がリスナールールとターゲットグループを書き換えるためのロール。
resource "aws_iam_role" "ecs_infrastructure" {
  count = local.enable_blue_green ? 1 : 0

  name               = "${var.project}-ecs-infrastructure"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume.json
}

resource "aws_iam_role_policy_attachment" "ecs_infrastructure" {
  count = local.enable_blue_green ? 1 : 0

  role       = aws_iam_role.ecs_infrastructure[0].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonECSInfrastructureRolePolicyForLoadBalancers"
}
