locals {
  github_oidc_url = "https://token.actions.githubusercontent.com"

  github_oidc_provider_arn = var.create_github_oidc_provider ? aws_iam_openid_connect_provider.github[0].arn : "arn:aws:iam::${local.account_id}:oidc-provider/token.actions.githubusercontent.com"

  enable_deploy_role = length(var.github_deploy_subjects) > 0
  enable_plan_role   = length(var.github_plan_subjects) > 0
}

# OIDC プロバイダーは、1つのアカウントに同じ URL で1つしか作れない。
# thumbprint_list は書かない。AWS は GitHub の証明書を信頼済みのルート CA で検証する。
resource "aws_iam_openid_connect_provider" "github" {
  count = var.create_github_oidc_provider ? 1 : 0

  url            = local.github_oidc_url
  client_id_list = ["sts.amazonaws.com"]
}

# ---- デプロイ用ロール（第10章、第11章） ----

data "aws_iam_policy_document" "github_deploy_assume" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.github_oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    # どのリポジトリのどのブランチからの実行かを sub で絞る。
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = var.github_deploy_subjects
    }
  }
}

resource "aws_iam_role" "github_deploy" {
  count = local.enable_deploy_role ? 1 : 0

  name               = "${var.project}-github-deploy"
  assume_role_policy = data.aws_iam_policy_document.github_deploy_assume.json
}

data "aws_iam_policy_document" "github_deploy" {
  # トークンの取得だけは、リポジトリを指定できない。
  statement {
    sid       = "EcrLogin"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    sid = "EcrPush"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:BatchGetImage",
      "ecr:CompleteLayerUpload",
      "ecr:DescribeImages",
      "ecr:InitiateLayerUpload",
      "ecr:PutImage",
      "ecr:UploadLayerPart",
    ]
    resources = [aws_ecr_repository.app.arn]
  }

  # DescribeTaskDefinition は、リソースを絞れない API。
  # RegisterTaskDefinition はタスク定義の ARN で絞れるが、ここでは絞っていない。
  statement {
    sid = "TaskDefinition"
    actions = [
      "ecs:DescribeTaskDefinition",
      "ecs:RegisterTaskDefinition",
    ]
    resources = ["*"]
  }

  # AWS から取ったタスク定義にはタグ（default_tags）が付いている。
  # タグ付きで登録するには、登録とは別にこの権限が要る。
  statement {
    sid       = "TagTaskDefinition"
    actions   = ["ecs:TagResource"]
    resources = ["arn:aws:ecs:${var.region}:${local.account_id}:task-definition/${aws_ecs_task_definition.app.family}:*"]

    condition {
      test     = "StringEquals"
      variable = "ecs:CreateAction"
      values   = ["RegisterTaskDefinition"]
    }
  }

  statement {
    sid = "UpdateService"
    actions = [
      "ecs:DescribeServices",
      "ecs:UpdateService",
    ]
    resources = [aws_ecs_service.app.arn]
  }

  # タスク定義に書かれた2つのロールを、ECS のタスクに渡すことだけを許す。
  statement {
    sid     = "PassRolesToTasks"
    actions = ["iam:PassRole"]
    resources = [
      aws_iam_role.execution.arn,
      aws_iam_role.task.arn,
    ]

    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["ecs-tasks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy" "github_deploy" {
  count = local.enable_deploy_role ? 1 : 0

  name   = "deploy"
  role   = aws_iam_role.github_deploy[0].id
  policy = data.aws_iam_policy_document.github_deploy.json
}

# ---- Terraform の plan 用ロール（第18章） ----

data "aws_iam_policy_document" "github_plan_assume" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.github_oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = var.github_plan_subjects
    }
  }
}

resource "aws_iam_role" "github_plan" {
  count = local.enable_plan_role ? 1 : 0

  name               = "${var.project}-github-plan"
  assume_role_policy = data.aws_iam_policy_document.github_plan_assume.json
}

# ReadOnlyAccess は、アカウント内のほかの S3 オブジェクトや SSM の値も読める。
# ほかのシステムがあるアカウントでは、対象を絞ったポリシーに替える。
resource "aws_iam_role_policy_attachment" "github_plan_readonly" {
  count = local.enable_plan_role ? 1 : 0

  role       = aws_iam_role.github_plan[0].name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

# plan でも state のロックは取るので、ロックファイルの書き込みと削除が要る。
data "aws_iam_policy_document" "github_plan_state" {
  statement {
    actions   = ["s3:ListBucket"]
    resources = ["arn:aws:s3:::${var.state_bucket}"]
  }

  statement {
    actions   = ["s3:GetObject"]
    resources = ["arn:aws:s3:::${var.state_bucket}/*"]
  }

  statement {
    actions = [
      "s3:PutObject",
      "s3:DeleteObject",
    ]
    resources = ["arn:aws:s3:::${var.state_bucket}/*.tflock"]
  }
}

resource "aws_iam_role_policy" "github_plan_state" {
  count = local.enable_plan_role ? 1 : 0

  name   = "state"
  role   = aws_iam_role.github_plan[0].id
  policy = data.aws_iam_policy_document.github_plan_state.json
}

# ---- Terraform の apply 用ロール（第18章。既定では作らない） ----

data "aws_iam_policy_document" "github_apply_assume" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.github_oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = var.github_apply_subjects
    }
  }
}

# IAM ロールまで作る構成なので、apply には管理者に近い権限が要る。
# 公開リポジトリから常に使える状態にしないよう、変数で明示したときだけ作る。
resource "aws_iam_role" "github_apply" {
  count = var.enable_terraform_apply_role ? 1 : 0

  name               = "${var.project}-github-apply"
  assume_role_policy = data.aws_iam_policy_document.github_apply_assume.json

  lifecycle {
    precondition {
      condition     = length(var.github_apply_subjects) > 0
      error_message = "enable_terraform_apply_role を true にするなら、github_apply_subjects を指定してください。"
    }
  }
}

resource "aws_iam_role_policy_attachment" "github_apply_admin" {
  count = var.enable_terraform_apply_role ? 1 : 0

  role       = aws_iam_role.github_apply[0].name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}
