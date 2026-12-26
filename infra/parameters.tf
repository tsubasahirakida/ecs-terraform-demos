# 本物のシークレットは Terraform のコードに書かない。
# ここでは仮の値で作り、あとから CLI やコンソールで書き換える。
resource "aws_ssm_parameter" "app_message" {
  name  = "/${var.project}/app-message"
  type  = "SecureString"
  value = "change-me"

  lifecycle {
    ignore_changes = [value]
  }
}
