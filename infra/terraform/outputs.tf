output "aws_region" { value = var.aws_region }
output "cluster_name" { value = module.eks.cluster_name }
output "cluster_endpoint" { value = module.eks.cluster_endpoint }
output "ecr_frontend_repository_url" { value = aws_ecr_repository.frontend.repository_url }
output "ecr_backend_repository_url" { value = aws_ecr_repository.backend.repository_url }
output "github_deploy_role_arn" {
  value       = aws_iam_role.github_deploy.arn
  description = "Set this as the GitHub Actions repository variable AWS_DEPLOY_ROLE_ARN."
}
output "frontend_service_name" { value = "aircraft-frontend" }

output "load_balancer_controller_role_arn" {
  value       = aws_iam_role.lbc.arn
  description = "Annotate the AWS Load Balancer Controller service account with this role ARN when installing its Helm chart."
}
output "vpc_id" { value = module.vpc.vpc_id }
