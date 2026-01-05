# ECR Repositories for Sandbox Services
# Creates ECR repositories, lifecycle policies, IAM user, and Secrets Manager entries
# All resources use eks_cluster_name as the prefix

# ============================================================================
# ECR Repositories
# ============================================================================

resource "aws_ecr_repository" "services" {
  for_each = toset(var.ecr_services)

  name                 = "${var.eks_cluster_name}-${each.key}"
  image_tag_mutability = var.ecr_image_tag_mutability

  # Force delete repository even if it contains images
  # This allows terraform destroy to work without manual image deletion
  force_delete = true

  image_scanning_configuration {
    scan_on_push = var.ecr_scan_on_push
  }

  encryption_configuration {
    encryption_type = var.ecr_encryption_type
    kms_key         = var.ecr_kms_key_arn
  }

  tags = merge(
    var.ecr_common_tags,
    {
      Service     = each.key
      ClusterName = var.eks_cluster_name
    }
  )
}

# ============================================================================
# ECR Lifecycle Policies
# ============================================================================

resource "aws_ecr_lifecycle_policy" "services" {
  for_each   = var.ecr_enable_lifecycle_policy ? toset(var.ecr_services) : []
  repository = aws_ecr_repository.services[each.key].name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Keep last ${var.ecr_lifecycle_keep_count} tagged images"
        selection = {
          tagStatus     = "tagged"
          tagPrefixList = var.ecr_lifecycle_tag_prefixes
          countType     = "imageCountMoreThan"
          countNumber   = var.ecr_lifecycle_keep_count
        }
        action = {
          type = "expire"
        }
      },
      {
        rulePriority = 2
        description  = "Remove untagged images after ${var.ecr_lifecycle_untagged_days} days"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = var.ecr_lifecycle_untagged_days
        }
        action = {
          type = "expire"
        }
      }
    ]
  })
}

# ============================================================================
# IAM User for GitHub Actions
# ============================================================================

resource "aws_iam_user" "github_actions" {
  count = var.ecr_create_github_actions_user ? 1 : 0
  name  = "${var.eks_cluster_name}-${var.ecr_github_actions_user_name}"
  path  = "/service-accounts/"

  # Force destroy user even if it has access keys, groups, or policies
  force_destroy = true

  tags = merge(
    var.ecr_common_tags,
    {
      Name        = "${var.eks_cluster_name}-${var.ecr_github_actions_user_name}"
      Purpose     = "GitHub Actions CI/CD"
      Application = "Sandbox"
      ClusterName = var.eks_cluster_name
    }
  )
}

# ============================================================================
# IAM Policy for ECR Access
# ============================================================================

resource "aws_iam_policy" "github_actions_ecr" {
  count = var.ecr_create_github_actions_user ? 1 : 0
  name  = "${var.eks_cluster_name}-${var.ecr_github_actions_user_name}-ECRAccess"
  path  = "/service-accounts/"

  description = "Allow GitHub Actions to push/pull images to ECR repositories for cluster ${var.eks_cluster_name}"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "GetAuthorizationToken"
        Effect = "Allow"
        Action = [
          "ecr:GetAuthorizationToken"
        ]
        Resource = "*"
      },
      {
        Sid    = "PushPullImages"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetDownloadUrlForLayer",
          "ecr:GetRepositoryPolicy",
          "ecr:DescribeRepositories",
          "ecr:ListImages",
          "ecr:DescribeImages",
          "ecr:BatchGetImage",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:PutImage"
        ]
        Resource = [
          for service in var.ecr_services :
          "arn:aws:ecr:${var.aws_region}:${data.aws_caller_identity.current.account_id}:repository/${var.eks_cluster_name}-${service}"
        ]
      },
      {
        Sid    = "DescribeImageScanFindings"
        Effect = "Allow"
        Action = [
          "ecr:DescribeImageScanFindings"
        ]
        Resource = [
          for service in var.ecr_services :
          "arn:aws:ecr:${var.aws_region}:${data.aws_caller_identity.current.account_id}:repository/${var.eks_cluster_name}-${service}"
        ]
      }
    ]
  })

  tags = var.ecr_common_tags
}

resource "aws_iam_user_policy_attachment" "github_actions_ecr" {
  count      = var.ecr_create_github_actions_user ? 1 : 0
  user       = aws_iam_user.github_actions[0].name
  policy_arn = aws_iam_policy.github_actions_ecr[0].arn
}

# ============================================================================
# IAM Access Key for GitHub Actions User
# ============================================================================

resource "aws_iam_access_key" "github_actions" {
  count = var.ecr_create_github_actions_user && var.ecr_create_access_key ? 1 : 0
  user  = aws_iam_user.github_actions[0].name
}

# ============================================================================
# AWS Secrets Manager - Store GitHub Actions Credentials
# ============================================================================

resource "aws_secretsmanager_secret" "github_actions_credentials" {
  count = var.ecr_create_github_actions_user && var.ecr_create_access_key && var.ecr_store_credentials_in_secrets_manager ? 1 : 0

  name_prefix             = "${var.eks_cluster_name}-github-actions-"
  description             = "AWS credentials for GitHub Actions to push images to ECR (cluster: ${var.eks_cluster_name})"
  recovery_window_in_days = var.ecr_secret_recovery_window_days

  # Force delete secret immediately during destroy (skip recovery window)
  force_overwrite_replica_secret = true

  tags = merge(
    var.ecr_common_tags,
    {
      Name        = "${var.eks_cluster_name}-github-actions-credentials"
      Purpose     = "GitHub Actions CI/CD Credentials"
      Application = "Sandbox"
      ClusterName = var.eks_cluster_name
    }
  )
}

resource "aws_secretsmanager_secret_version" "github_actions_credentials" {
  count     = var.ecr_create_github_actions_user && var.ecr_create_access_key && var.ecr_store_credentials_in_secrets_manager ? 1 : 0
  secret_id = aws_secretsmanager_secret.github_actions_credentials[0].id

  secret_string = jsonencode({
    access_key_id     = aws_iam_access_key.github_actions[0].id
    secret_access_key = aws_iam_access_key.github_actions[0].secret
    region            = var.aws_region
    cluster_name      = var.eks_cluster_name
    repositories = {
      for service in var.ecr_services :
      service => aws_ecr_repository.services[service].repository_url
    }
  })
}

# ============================================================================
# Cleanup Script for Manual ECR Image Deletion (Backup Method)
# ============================================================================

# Create a cleanup script that can be run manually if force_delete doesn't work
resource "local_file" "ecr_cleanup_script" {
  content = templatefile("${path.module}/ecr-cleanup.sh.tpl", {
    cluster_name = var.eks_cluster_name
    aws_region   = var.aws_region
    services     = var.ecr_services
  })

  filename        = "${path.module}/ecr-cleanup-${var.eks_cluster_name}.sh"
  file_permission = "0755"
}

# ============================================================================
# Data Sources
# ============================================================================
# Note: aws_caller_identity.current is already defined in octopus-worker.tf

# ============================================================================
# ECR Repository Deletion Notes
# ============================================================================

# The ECR repositories are configured with force_delete = true
# This means:
# - terraform destroy will automatically delete all images in each repository
# - No manual cleanup required before destroying
# - Repositories can be destroyed even if they contain images
# 
# If force_delete doesn't work for some reason, you can:
# 1. Run the generated cleanup script:
#    ./ecr-cleanup-{cluster_name}.sh
# 
# 2. Manually delete images:
#    aws ecr batch-delete-image \
#      --repository-name {cluster_name}-{service} \
#      --image-ids "$(aws ecr list-images --repository-name {cluster_name}-{service} --query 'imageIds[*]' --output json)" \
#      --region us-east-1
# 
# 3. Force delete repository:
#    aws ecr delete-repository \
#      --repository-name {cluster_name}-{service} \
#      --force \
#      --region us-east-1