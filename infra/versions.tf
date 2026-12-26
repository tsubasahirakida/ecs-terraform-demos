terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75"
    }
  }

  # バケット名はアカウント ID を含むので、ここには書かない。
  # terraform init -backend-config="bucket=..." で渡す。
  backend "s3" {
    key          = "ecs-demo/terraform.tfstate"
    region       = "ap-northeast-1"
    use_lockfile = true
  }
}
