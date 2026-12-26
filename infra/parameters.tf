# 本物のシークレットは Terraform のコードに書かない。
# ここでは仮の値で作り、あとから CLI やコンソールで書き換える。
# 書き換えた値も、次の apply で読み直され、state に平文で残る。
# ignore_changes は差分を無視するだけなので、state のバケットも守る必要がある。
resource "aws_ssm_parameter" "app_message" {
  name  = "/${var.project}/app-message"
  type  = "SecureString"
  value = "change-me"

  lifecycle {
    ignore_changes = [value]
  }
}
