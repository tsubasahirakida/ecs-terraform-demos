# ecs-terraform-demos

Zenn の本「ECS を「タスク1つ」から Terraform で組み立てる」のデモです。
Go の小さな HTTP サーバーを、ECS on Fargate で動かし、GitHub Actions でデプロイします。

```
ブラウザ → ALB → ECS のサービス（Fargate のタスク ×2） ← ECR のイメージ
                                                        ↑
                              GitHub Actions（OIDC でロールを引き受けて push とデプロイ）
```

> **注意**：`infra` を apply すると料金がかかります。ALB とタスク2つで、東京リージョンでは1時間あたりおよそ 0.07 USD です（2026-12-26 時点の単価から計算）。試し終わったら、必ず「片付け」の手順で消してください。

## 確認した状況

| 内容 | 状況 |
| --- | --- |
| アプリのビルドと手元での実行 | 確認済み |
| `terraform validate`、`terraform test`（プロバイダーをモックにした検査） | 確認済み |
| AWS への `terraform apply` と `destroy`（東京リージョン） | 確認済み（2026-12-27） |
| GitHub Actions からのデプロイ（ローリング更新、失敗時の巻き戻し、Blue/Green） | 確認済み（2026-12-27） |
| PR での `terraform plan` | 確認済み（2026-12-27） |
| GitHub Actions からの `terraform apply`（`enable_terraform_apply_role`） | **未実行** |
| 独自ドメインと HTTPS（`domain_name`） | **未実行** |

## 構成

| 場所 | 内容 |
| --- | --- |
| `app/` | Go の HTTP サーバーと Dockerfile |
| `bootstrap/` | Terraform の state を置く S3 バケット |
| `infra/` | VPC、ECR、ECS、ALB、IAM、Route 53 と ACM（任意） |
| `infra/tests/` | 変数の組み合わせを AWS なしで確かめるテスト |
| `.github/workflows/deploy.yml` | イメージをビルドして ECS にデプロイ |
| `.github/workflows/terraform.yml` | PR で `fmt`、`validate`、`test`、`plan` |

`infra/` のファイルと、作るものの対応は次のとおりです。

| ファイル | 作るもの |
| --- | --- |
| `network.tf` | VPC、パブリックサブネット2つ、セキュリティグループ |
| `ecr.tf` | イメージの置き場 |
| `task_definition.tf` | タスク定義、ロググループ |
| `iam.tf` | タスク実行ロール、タスクロール |
| `alb.tf` | ALB、ターゲットグループ、リスナー |
| `service.tf` | クラスター、サービス |
| `parameters.tf` | SSM パラメータストアのシークレット |
| `github_oidc.tf` | GitHub の OIDC プロバイダー、デプロイ用と plan 用のロール |
| `blue_green.tf` | Blue/Green デプロイ用のターゲットグループとロール（任意） |
| `dns.tf` | 証明書、HTTPS リスナー、DNS レコード（任意） |

## 要るもの

- Terraform 1.17 以上
- Docker
- AWS CLI と、リソースを作れる権限のある認証情報
- GitHub CLI（Actions の Variables を設定するときに使う）

## 手元でアプリを動かす

```sh
docker build --build-arg GIT_SHA=local -t ecs-demo-app:local app
docker run --rm -p 8080:8080 ecs-demo-app:local
```

別のターミナルで確かめます。

```sh
curl localhost:8080/
curl localhost:8080/healthz
```

`-e FAIL_HEALTHCHECK=true` を付けて起動すると、`/healthz` が 500 を返します。

## AWS に作る

### 1. state 用のバケットを作る

```sh
cd bootstrap
terraform init
terraform apply
```

出力された `state_bucket` を控えます。

### 2. ECR だけを先に作る

ECR が空のままサービスを作ると、タスクがイメージを取得できず起動に失敗します。
そのため、最初の1回だけ、ECR を先に作ってイメージを入れます。

```sh
cd ../infra
cp terraform.tfvars.example terraform.tfvars
terraform init -backend-config="bucket=<state_bucket の値>"
terraform apply -target=aws_ecr_repository.app
```

`terraform.tfvars` は、このままで進められます。GitHub Actions からデプロイするときに `github_deploy_subjects` を書き換えます。

### 3. 最初のイメージを push する

```sh
export AWS_REGION=ap-northeast-1
REPO=$(terraform output -raw ecr_repository_url)
aws ecr get-login-password | docker login --username AWS --password-stdin "${REPO%%/*}"
docker build --platform linux/arm64 --build-arg GIT_SHA=initial -t "$REPO:initial" ../app
docker push "$REPO:initial"
```

### 4. 残りを作る

```sh
terraform apply
curl "$(terraform output -raw app_url)/"
```

タスクが起動して ALB のヘルスチェックに通るまで、1〜2分かかります。

## GitHub Actions でデプロイする

先に、`terraform.tfvars` の `github_deploy_subjects` を自分のリポジトリの値に書き換えて `terraform apply` します。デプロイ用のロールが作られます。

次に、`terraform output` の値を、リポジトリの Variables に入れます。
ロールの ARN だけは、アカウント ID を含むのでシークレットに入れます（公開リポジトリのログに出さないためです）。

```sh
gh secret set AWS_DEPLOY_ROLE_ARN --body "$(terraform output -raw github_deploy_role_arn)"
gh variable set AWS_REGION --body ap-northeast-1
gh variable set ECR_REPOSITORY --body "$(terraform output -raw ecr_repository_name)"
gh variable set ECS_CLUSTER --body "$(terraform output -raw cluster_name)"
gh variable set ECS_SERVICE --body "$(terraform output -raw service_name)"
gh variable set ECS_TASK_FAMILY --body "$(terraform output -raw task_definition_family)"
gh variable set CONTAINER_NAME --body "$(terraform output -raw container_name)"
```

`app/` を変更して `main` に push すると、`deploy.yml` が動きます。
`ECS_SERVICE` が空のあいだは、ジョブはスキップされます。

## 片付け

```sh
cd infra
terraform destroy
cd ../bootstrap
```

GitHub Actions が登録したタスク定義のリビジョンは、Terraform の管理外なので残ります。料金はかかりませんが、消すなら1つずつ登録を解除します。

```sh
aws ecs list-task-definitions --family-prefix ecs-demo-app
aws ecs deregister-task-definition --task-definition ecs-demo-app:2
```

デプロイのワークフローが動かないよう、リポジトリの Variables から `ECS_SERVICE` も消しておきます。

state 用のバケットはバージョニングを有効にしているので、中身を消してから `terraform destroy` します。
バケットを残す場合の料金は、state のファイルの保存分だけです。

## テスト

AWS の認証なしで動きます。

```sh
cd infra
terraform init -backend=false
terraform validate
terraform test
```
