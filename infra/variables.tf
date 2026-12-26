variable "region" {
  description = "リソースを作るリージョン"
  type        = string
  default     = "ap-northeast-1"
}

variable "project" {
  description = "リソース名の接頭辞"
  type        = string
  default     = "ecs-demo"
}

variable "image_tag" {
  description = "最初のタスク定義で使うイメージのタグ。以降のタグは CI が決める"
  type        = string
  default     = "initial"
}

variable "desired_count" {
  description = "サービスが動かし続けるタスクの数"
  type        = number
  default     = 2
}

variable "deployment_strategy" {
  description = "デプロイ方式。ROLLING か BLUE_GREEN"
  type        = string
  default     = "ROLLING"

  validation {
    condition     = contains(["ROLLING", "BLUE_GREEN"], var.deployment_strategy)
    error_message = "deployment_strategy は ROLLING か BLUE_GREEN にしてください。"
  }
}

variable "bake_time_in_minutes" {
  description = "Blue/Green で切り替えたあと、古いタスクを残しておく時間（分）"
  type        = number
  default     = 2
}

variable "domain_name" {
  description = "Route 53 にホストゾーンがあるドメイン名。空なら HTTP だけで動かす"
  type        = string
  default     = ""
}

variable "subdomain" {
  description = "アプリを公開するサブドメイン。domain_name が空なら使わない"
  type        = string
  default     = "app"
}

variable "create_github_oidc_provider" {
  description = "GitHub の OIDC プロバイダーを作るか。アカウントに既にあるなら false"
  type        = bool
  default     = true
}

variable "github_deploy_subjects" {
  description = "デプロイ用ロールを引き受けられる OIDC トークンの sub。空ならロールを作らない"
  type        = list(string)
  default     = []
}

variable "github_plan_subjects" {
  description = "plan 用ロールを引き受けられる OIDC トークンの sub。空ならロールを作らない"
  type        = list(string)
  default     = []
}

variable "enable_terraform_apply_role" {
  description = "GitHub Actions から apply するための強い権限のロールを作るか"
  type        = bool
  default     = false
}

variable "github_apply_subjects" {
  description = "apply 用ロールを引き受けられる OIDC トークンの sub"
  type        = list(string)
  default     = []
}

variable "state_bucket" {
  description = "state を置いた S3 バケットの名前。plan 用ロールの権限に使う"
  type        = string
  default     = ""
}
