# ECR Repository Variables
# Variables for Sandbox ECR repositories and GitHub Actions IAM user
# Note: eks_cluster_name is used as the prefix for all ECR repositories

# ============================================================================
# ECR Repository Configuration
# ============================================================================

variable "ecr_services" {
  description = "List of microservices to create ECR repositories for"
  type        = list(string)
  default     = ["vote", "worker", "result", "d20", "name-generator"]
}

variable "ecr_image_tag_mutability" {
  description = "Image tag mutability setting (MUTABLE or IMMUTABLE)"
  type        = string
  default     = "MUTABLE"

  validation {
    condition     = contains(["MUTABLE", "IMMUTABLE"], var.ecr_image_tag_mutability)
    error_message = "Image tag mutability must be either MUTABLE or IMMUTABLE."
  }
}

variable "ecr_scan_on_push" {
  description = "Enable automatic image scanning on push"
  type        = bool
  default     = true
}

variable "ecr_encryption_type" {
  description = "Encryption type for ECR repositories (AES256 or KMS)"
  type        = string
  default     = "AES256"

  validation {
    condition     = contains(["AES256", "KMS"], var.ecr_encryption_type)
    error_message = "Encryption type must be either AES256 or KMS."
  }
}

variable "ecr_kms_key_arn" {
  description = "ARN of KMS key for ECR encryption (only used if ecr_encryption_type = KMS)"
  type        = string
  default     = null
}

# ============================================================================
# ECR Lifecycle Policy Configuration
# ============================================================================

variable "ecr_enable_lifecycle_policy" {
  description = "Enable lifecycle policies to automatically clean up old images"
  type        = bool
  default     = true
}

variable "ecr_lifecycle_keep_count" {
  description = "Number of tagged images to keep per repository"
  type        = number
  default     = 10
}

variable "ecr_lifecycle_tag_prefixes" {
  description = "List of tag prefixes to apply lifecycle policy to"
  type        = list(string)
  default     = ["main", "master", "develop", "staging", "production"]
}

variable "ecr_lifecycle_untagged_days" {
  description = "Number of days to keep untagged images before expiring"
  type        = number
  default     = 1
}

# ============================================================================
# GitHub Actions IAM User Configuration
# ============================================================================

variable "ecr_create_github_actions_user" {
  description = "Create IAM user for GitHub Actions with ECR push/pull permissions"
  type        = bool
  default     = true
}

variable "ecr_github_actions_user_name" {
  description = "Name of IAM user for GitHub Actions"
  type        = string
  default     = "github-actions-sandbox"
}

variable "ecr_create_access_key" {
  description = "Create access key for GitHub Actions user"
  type        = bool
  default     = true
}

# ============================================================================
# AWS Secrets Manager Configuration
# ============================================================================

variable "ecr_store_credentials_in_secrets_manager" {
  description = "Store GitHub Actions credentials in AWS Secrets Manager"
  type        = bool
  default     = true
}

variable "ecr_secret_recovery_window_days" {
  description = "Number of days to retain secret in Secrets Manager after deletion (0-30)"
  type        = number
  default     = 7

  validation {
    condition     = var.ecr_secret_recovery_window_days >= 0 && var.ecr_secret_recovery_window_days <= 30
    error_message = "Recovery window must be between 0 and 30 days."
  }
}

# ============================================================================
# Tagging Configuration
# ============================================================================

variable "ecr_common_tags" {
  description = "Common tags to apply to all ECR resources"
  type        = map(string)
  default = {
    Application = "Sandbox"
    ManagedBy   = "Terraform"
    Component   = "ECR"
  }
}