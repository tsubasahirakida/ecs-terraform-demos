# 変数の組み合わせごとに、式が成り立つかを AWS に触らずに確かめる。
# mock_provider は API を呼ばず、作り物の値を返す。

mock_provider "aws" {
  override_data {
    target = data.aws_availability_zones.available
    values = {
      names = ["ap-northeast-1a", "ap-northeast-1c", "ap-northeast-1d"]
    }
  }

  override_data {
    target = data.aws_caller_identity.current
    values = {
      account_id = "123456789012"
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::123456789012:role/mock"
    }
  }

  mock_resource "aws_iam_openid_connect_provider" {
    defaults = {
      arn = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com"
    }
  }

  mock_resource "aws_lb" {
    defaults = {
      arn      = "arn:aws:elasticloadbalancing:ap-northeast-1:123456789012:loadbalancer/app/mock/0123456789abcdef"
      dns_name = "mock-123456789.ap-northeast-1.elb.amazonaws.com"
      zone_id  = "Z14GRHDCWA56QT"
    }
  }

  mock_resource "aws_lb_target_group" {
    defaults = {
      arn = "arn:aws:elasticloadbalancing:ap-northeast-1:123456789012:targetgroup/mock/0123456789abcdef"
    }
  }

  mock_resource "aws_lb_listener" {
    defaults = {
      arn = "arn:aws:elasticloadbalancing:ap-northeast-1:123456789012:listener/app/mock/0123456789abcdef/0123456789abcdef"
    }
  }

  mock_resource "aws_lb_listener_rule" {
    defaults = {
      arn = "arn:aws:elasticloadbalancing:ap-northeast-1:123456789012:listener-rule/app/mock/0123456789abcdef/0123456789abcdef/0123456789abcdef"
    }
  }

  mock_resource "aws_acm_certificate" {
    defaults = {
      arn = "arn:aws:acm:ap-northeast-1:123456789012:certificate/00000000-0000-0000-0000-000000000000"
      domain_validation_options = [
        {
          domain_name           = "app.example.com"
          resource_record_name  = "_mock.app.example.com."
          resource_record_type  = "CNAME"
          resource_record_value = "_mock.acm-validations.aws."
        }
      ]
    }
  }

  mock_resource "aws_acm_certificate_validation" {
    defaults = {
      certificate_arn = "arn:aws:acm:ap-northeast-1:123456789012:certificate/00000000-0000-0000-0000-000000000000"
    }
  }

  mock_resource "aws_ssm_parameter" {
    defaults = {
      arn = "arn:aws:ssm:ap-northeast-1:123456789012:parameter/ecs-demo/app-message"
    }
  }

  mock_resource "aws_ecr_repository" {
    defaults = {
      arn            = "arn:aws:ecr:ap-northeast-1:123456789012:repository/ecs-demo-app"
      repository_url = "123456789012.dkr.ecr.ap-northeast-1.amazonaws.com/ecs-demo-app"
    }
  }
}

run "defaults" {
  command = apply

  # 手元に terraform.tfvars があるとテストにも読み込まれるので、既定の値を明示する。
  variables {
    deployment_strategy    = "ROLLING"
    domain_name            = ""
    github_deploy_subjects = []
  }

  assert {
    condition     = startswith(output.app_url, "http://")
    error_message = "ドメインなしでは HTTP の URL になるはず"
  }

  assert {
    condition     = output.github_deploy_role_arn == null
    error_message = "sub を渡していないので、デプロイ用ロールは作られないはず"
  }

  assert {
    condition     = length(aws_lb_target_group.green) == 0
    error_message = "ローリング更新では green のターゲットグループは作られないはず"
  }
}

run "github_roles" {
  command = apply

  variables {
    github_deploy_subjects      = ["repo:your-name@1/ecs-terraform-demos@2:ref:refs/heads/main"]
    github_plan_subjects        = ["repo:your-name@1/ecs-terraform-demos@2:pull_request"]
    github_apply_subjects       = ["repo:your-name@1/ecs-terraform-demos@2:environment:production"]
    enable_terraform_apply_role = true
    state_bucket                = "ecs-demo-tfstate-123456789012"
  }

  assert {
    condition     = output.github_deploy_role_arn != null
    error_message = "デプロイ用ロールが作られるはず"
  }

  assert {
    condition     = output.github_plan_role_arn != null
    error_message = "plan 用ロールが作られるはず"
  }

  assert {
    condition     = output.github_apply_role_arn != null
    error_message = "apply 用ロールが作られるはず"
  }
}

run "apply_role_needs_subjects" {
  command = plan

  variables {
    enable_terraform_apply_role = true
    github_apply_subjects       = []
  }

  expect_failures = [aws_iam_role.github_apply]
}

run "blue_green" {
  command = apply

  variables {
    deployment_strategy = "BLUE_GREEN"
  }

  assert {
    condition     = length(aws_lb_target_group.green) == 1
    error_message = "green のターゲットグループが作られるはず"
  }

  assert {
    condition     = length(aws_ecs_service.app.deployment_circuit_breaker) == 0
    error_message = "Blue/Green ではサーキットブレーカーを付けないはず"
  }
}

run "https" {
  command = apply

  variables {
    domain_name = "example.com"
  }

  assert {
    condition     = output.app_url == "https://app.example.com"
    error_message = "ドメインを入れたら HTTPS の URL になるはず"
  }

  assert {
    condition     = aws_lb_listener_rule.app.listener_arn == aws_lb_listener.https[0].arn
    error_message = "アプリへのルールは HTTPS のリスナーに付くはず"
  }
}

run "invalid_strategy" {
  command = plan

  variables {
    deployment_strategy = "CANARY"
  }

  expect_failures = [var.deployment_strategy]
}
