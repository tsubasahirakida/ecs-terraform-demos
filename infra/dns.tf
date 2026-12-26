# domain_name を入れたときだけ作るもの。
# ホストゾーンは作らず、Route 53 に既にあるものを使う。

locals {
  fqdn = local.enable_https ? "${var.subdomain}.${var.domain_name}" : ""
}

data "aws_route53_zone" "main" {
  count = local.enable_https ? 1 : 0

  name         = var.domain_name
  private_zone = false
}

resource "aws_acm_certificate" "app" {
  count = local.enable_https ? 1 : 0

  domain_name       = local.fqdn
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

# ACM が指定した CNAME を置いて、ドメインの持ち主だと示す。
# 証明書に載せる名前が1つなので、検証用のレコードも1つ。
resource "aws_route53_record" "cert_validation" {
  count = local.enable_https ? 1 : 0

  zone_id         = data.aws_route53_zone.main[0].zone_id
  name            = one(aws_acm_certificate.app[0].domain_validation_options).resource_record_name
  type            = one(aws_acm_certificate.app[0].domain_validation_options).resource_record_type
  records         = [one(aws_acm_certificate.app[0].domain_validation_options).resource_record_value]
  ttl             = 60
  allow_overwrite = true
}

# 検証が終わって証明書が発行されるまで、ここで待つ。
resource "aws_acm_certificate_validation" "app" {
  count = local.enable_https ? 1 : 0

  certificate_arn         = aws_acm_certificate.app[0].arn
  validation_record_fqdns = [aws_route53_record.cert_validation[0].fqdn]
}

resource "aws_lb_listener" "https" {
  count = local.enable_https ? 1 : 0

  load_balancer_arn = aws_lb.main.arn
  port              = 443
  protocol          = "HTTPS"

  # API や Terraform で作ると既定は古いポリシーになるので、明示する。
  ssl_policy      = "ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09"
  certificate_arn = aws_acm_certificate_validation.app[0].certificate_arn

  default_action {
    type = "fixed-response"

    fixed_response {
      content_type = "text/plain"
      message_body = "not found"
      status_code  = "404"
    }
  }
}

resource "aws_route53_record" "app" {
  count = local.enable_https ? 1 : 0

  zone_id = data.aws_route53_zone.main[0].zone_id
  name    = local.fqdn
  type    = "A"

  alias {
    name                   = aws_lb.main.dns_name
    zone_id                = aws_lb.main.zone_id
    evaluate_target_health = true
  }
}
