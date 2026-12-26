output "app_url" {
  description = "アプリの URL"
  value       = local.enable_https ? "https://${local.fqdn}" : "http://${aws_lb.main.dns_name}"
}

output "ecr_repository_url" {
  description = "イメージの push 先"
  value       = aws_ecr_repository.app.repository_url
}

output "ecr_repository_name" {
  description = "GitHub の Variables の ECR_REPOSITORY に入れる値"
  value       = aws_ecr_repository.app.name
}

output "cluster_name" {
  description = "GitHub の Variables の ECS_CLUSTER に入れる値"
  value       = aws_ecs_cluster.main.name
}

output "service_name" {
  description = "GitHub の Variables の ECS_SERVICE に入れる値"
  value       = aws_ecs_service.app.name
}

output "task_definition_family" {
  description = "GitHub の Variables の ECS_TASK_FAMILY に入れる値"
  value       = aws_ecs_task_definition.app.family
}

output "container_name" {
  description = "GitHub の Variables の CONTAINER_NAME に入れる値"
  value       = local.container_name
}

output "log_group" {
  description = "アプリのログが入るロググループ"
  value       = aws_cloudwatch_log_group.app.name
}

output "github_deploy_role_arn" {
  description = "GitHub の Variables の AWS_DEPLOY_ROLE_ARN に入れる値"
  value       = local.enable_deploy_role ? aws_iam_role.github_deploy[0].arn : null
}

output "github_plan_role_arn" {
  description = "GitHub の Variables の AWS_PLAN_ROLE_ARN に入れる値"
  value       = local.enable_plan_role ? aws_iam_role.github_plan[0].arn : null
}

output "github_apply_role_arn" {
  description = "GitHub の Variables の AWS_APPLY_ROLE_ARN に入れる値"
  value       = var.enable_terraform_apply_role ? aws_iam_role.github_apply[0].arn : null
}
