provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = var.project
      ManagedBy = "terraform"
    }
  }
}

data "aws_caller_identity" "current" {}

data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  account_id = data.aws_caller_identity.current.account_id

  container_name = "app"
  container_port = 8080

  enable_https      = var.domain_name != ""
  enable_blue_green = var.deployment_strategy == "BLUE_GREEN"
}
