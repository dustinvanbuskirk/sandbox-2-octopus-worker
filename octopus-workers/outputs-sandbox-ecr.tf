# ECR Outputs
# Output values for ECR repositories and GitHub Actions integration

# ============================================================================
# ECR Repository Information
# ============================================================================

output "ecr_cluster_name" {
  description = "EKS cluster name used as prefix for ECR repositories"
  value       = var.eks_cluster_name
}

output "ecr_repository_urls" {
  description = "Map of service names to ECR repository URLs"
  value = {
    for service in var.ecr_services :
    service => aws_ecr_repository.services[service].repository_url
  }
}

output "ecr_repository_arns" {
  description = "Map of service names to ECR repository ARNs"
  value = {
    for service in var.ecr_services :
    service => aws_ecr_repository.services[service].arn
  }
}

output "ecr_repository_names" {
  description = "Map of service names to full ECR repository names (cluster-service)"
  value = {
    for service in var.ecr_services :
    service => aws_ecr_repository.services[service].name
  }
}

output "ecr_registry_id" {
  description = "ECR registry ID (AWS account ID)"
  value       = data.aws_caller_identity.current.account_id
}

# ============================================================================
# GitHub Actions IAM User Outputs
# ============================================================================

output "github_actions_user_name" {
  description = "Name of the GitHub Actions IAM user"
  value       = var.ecr_create_github_actions_user ? aws_iam_user.github_actions[0].name : ""
}

output "github_actions_user_arn" {
  description = "ARN of the GitHub Actions IAM user"
  value       = var.ecr_create_github_actions_user ? aws_iam_user.github_actions[0].arn : ""
}

output "github_actions_access_key_id" {
  description = "Access Key ID for GitHub Actions user (sensitive)"
  value       = var.ecr_create_github_actions_user && var.ecr_create_access_key ? aws_iam_access_key.github_actions[0].id : ""
  sensitive   = true
}

output "github_actions_secret_access_key" {
  description = "Secret Access Key for GitHub Actions user (sensitive)"
  value       = var.ecr_create_github_actions_user && var.ecr_create_access_key ? aws_iam_access_key.github_actions[0].secret : ""
  sensitive   = true
}

# ============================================================================
# AWS Secrets Manager Outputs
# ============================================================================

output "github_actions_secret_arn" {
  description = "ARN of the Secrets Manager secret containing GitHub Actions credentials"
  value       = var.ecr_create_github_actions_user && var.ecr_create_access_key && var.ecr_store_credentials_in_secrets_manager ? aws_secretsmanager_secret.github_actions_credentials[0].arn : ""
}

output "github_actions_secret_name" {
  description = "Name of the Secrets Manager secret containing GitHub Actions credentials"
  value       = var.ecr_create_github_actions_user && var.ecr_create_access_key && var.ecr_store_credentials_in_secrets_manager ? aws_secretsmanager_secret.github_actions_credentials[0].name : ""
}

# ============================================================================
# GitHub Secrets Setup Instructions
# ============================================================================

output "github_secrets_setup_instructions" {
  description = "Instructions for setting up GitHub secrets"
  value = var.ecr_create_github_actions_user && var.ecr_create_access_key ? (
    var.ecr_store_credentials_in_secrets_manager ? 
    <<-EOT
    
    GitHub Secrets Setup (Credentials stored in AWS Secrets Manager)
    ==================================================================
    
    Option 1: Retrieve from Secrets Manager and add to GitHub manually
    -------------------------------------------------------------------
    
    # Get credentials from Secrets Manager
    aws secretsmanager get-secret-value \
      --secret-id ${aws_secretsmanager_secret.github_actions_credentials[0].name} \
      --query SecretString \
      --output text | jq -r
    
    Then add to GitHub:
    Repository → Settings → Secrets and variables → Actions → New repository secret
    
    1. AWS_ACCESS_KEY_ID: (copy from JSON output)
    2. AWS_SECRET_ACCESS_KEY: (copy from JSON output)
    
    
    Option 2: Use Terraform outputs (secrets visible in state)
    -----------------------------------------------------------
    
    # View access key (sensitive - be careful)
    terraform output -raw github_actions_access_key_id
    
    # View secret key (sensitive - be careful)
    terraform output -raw github_actions_secret_access_key
    
    
    GitHub Workflow Configuration
    ------------------------------
    
    Update your .github/workflows/build-and-push.yml:
    
    env:
      ECR_REPOSITORY_PREFIX: ${var.eks_cluster_name}
      AWS_REGION: ${var.aws_region}
    
    Repository naming: {cluster_name}-{service}
    Example: ${var.eks_cluster_name}-vote
    
    EOT
    :
    <<-EOT
    
    GitHub Secrets Setup (Credentials NOT stored in Secrets Manager)
    =================================================================
    
    Add these secrets to your GitHub repository:
    Repository → Settings → Secrets and variables → Actions → New repository secret
    
    1. AWS_ACCESS_KEY_ID
       terraform output -raw github_actions_access_key_id
    
    2. AWS_SECRET_ACCESS_KEY
       terraform output -raw github_actions_secret_access_key
    
    
    GitHub Workflow Configuration
    ------------------------------
    
    Update your .github/workflows/build-and-push.yml:
    
    env:
      ECR_REPOSITORY_PREFIX: ${var.eks_cluster_name}
      AWS_REGION: ${var.aws_region}
    
    Repository naming: {cluster_name}-{service}
    Example: ${var.eks_cluster_name}-vote
    
    EOT
  ) : "GitHub Actions user not created (ecr_create_github_actions_user = false)"
}

# ============================================================================
# ECR Repository URLs for Easy Reference
# ============================================================================

output "ecr_vote_repository_url" {
  description = "Full ECR repository URL for vote service"
  value       = aws_ecr_repository.services["vote"].repository_url
}

output "ecr_worker_repository_url" {
  description = "Full ECR repository URL for worker service"
  value       = aws_ecr_repository.services["worker"].repository_url
}

output "ecr_result_repository_url" {
  description = "Full ECR repository URL for result service"
  value       = aws_ecr_repository.services["result"].repository_url
}

output "ecr_d20_repository_url" {
  description = "Full ECR repository URL for d20 service"
  value       = aws_ecr_repository.services["d20"].repository_url
}

output "ecr_name_generator_repository_url" {
  description = "Full ECR repository URL for name-generator service"
  value       = aws_ecr_repository.services["name-generator"].repository_url
}

# ============================================================================
# Docker Pull/Push Commands
# ============================================================================

output "ecr_login_command" {
  description = "Command to authenticate Docker with ECR"
  value       = "aws ecr get-login-password --region ${var.aws_region} | docker login --username AWS --password-stdin ${data.aws_caller_identity.current.account_id}.dkr.ecr.${var.aws_region}.amazonaws.com"
}

output "docker_build_and_push_examples" {
  description = "Example commands to build and push Docker images"
  value       = <<-EOT
    # Login to ECR
    aws ecr get-login-password --region ${var.aws_region} | docker login --username AWS --password-stdin ${data.aws_caller_identity.current.account_id}.dkr.ecr.${var.aws_region}.amazonaws.com
    
    # Build and push vote service
    docker build -t ${aws_ecr_repository.services["vote"].repository_url}:latest ./vote
    docker push ${aws_ecr_repository.services["vote"].repository_url}:latest
    
    # Build and push worker service
    docker build -t ${aws_ecr_repository.services["worker"].repository_url}:latest ./worker
    docker push ${aws_ecr_repository.services["worker"].repository_url}:latest
    
    # Build and push result service
    docker build -t ${aws_ecr_repository.services["result"].repository_url}:latest ./result
    docker push ${aws_ecr_repository.services["result"].repository_url}:latest
    
    # Build and push d20 service
    docker build -t ${aws_ecr_repository.services["d20"].repository_url}:latest ./d20
    docker push ${aws_ecr_repository.services["d20"].repository_url}:latest
    
    # Build and push name-generator service
    docker build -t ${aws_ecr_repository.services["name-generator"].repository_url}:latest ./name-generator
    docker push ${aws_ecr_repository.services["name-generator"].repository_url}:latest
  EOT
}

# ============================================================================
# Secrets Manager Retrieval Commands
# ============================================================================

output "retrieve_github_credentials_command" {
  description = "Command to retrieve GitHub Actions credentials from Secrets Manager"
  value       = var.ecr_create_github_actions_user && var.ecr_store_credentials_in_secrets_manager ? (
    "aws secretsmanager get-secret-value --secret-id ${aws_secretsmanager_secret.github_actions_credentials[0].name} --query SecretString --output text | jq -r"
  ) : "Credentials not stored in Secrets Manager"
}

# ============================================================================
# ECR Configuration Summary
# ============================================================================

output "ecr_configuration_summary" {
  description = "Summary of ECR configuration"
  value = {
    cluster_name          = var.eks_cluster_name
    region                = var.aws_region
    repositories          = var.ecr_services
    repository_count      = length(var.ecr_services)
    image_tag_mutability  = var.ecr_image_tag_mutability
    scan_on_push          = var.ecr_scan_on_push
    encryption_type       = var.ecr_encryption_type
    lifecycle_enabled     = var.ecr_enable_lifecycle_policy
    lifecycle_keep_count  = var.ecr_lifecycle_keep_count
    github_user_created   = var.ecr_create_github_actions_user
    credentials_in_sm     = var.ecr_store_credentials_in_secrets_manager
  }
}

# ============================================================================
# Quick Reference Output
# ============================================================================

output "ecr_quick_reference" {
  description = "Quick reference for ECR repositories and GitHub Actions setup"
  value       = <<-EOT
    
    ╔═══════════════════════════════════════════════════════════════╗
    ║                   ECR Repositories - Quick Reference                 ║
    ╚═══════════════════════════════════════════════════════════════╝
    
    Cluster: ${var.eks_cluster_name}
    Region: ${var.aws_region}
    Registry: ${data.aws_caller_identity.current.account_id}.dkr.ecr.${var.aws_region}.amazonaws.com
    
    Repositories Created:
    ${join("\n    ", [for service in var.ecr_services : "• ${var.eks_cluster_name}-${service}"])}
    
    GitHub Workflow Configuration:
    ------------------------------
    Update .github/workflows/build-and-push.yml:
    
      env:
        ECR_REPOSITORY_PREFIX: ${var.eks_cluster_name}
        AWS_REGION: ${var.aws_region}
    
    ${var.ecr_create_github_actions_user ? (
      var.ecr_store_credentials_in_secrets_manager ?
      "Credentials Location:\n    AWS Secrets Manager: ${aws_secretsmanager_secret.github_actions_credentials[0].name}"
      :
      "Credentials:\n    Run: terraform output github_actions_access_key_id\n    Run: terraform output github_actions_secret_access_key"
    ) : ""}
    
  EOT
}