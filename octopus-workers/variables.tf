# Input variables for Octopus Workers deployment
# Resource-specific variables

# ============================================================================
# AWS Configuration
# ============================================================================

variable "aws_region" {
  description = "AWS region for deployment"
  type        = string
  default     = "us-east-1"
}

variable "aws_account_id" {
  description = "AWS Account ID"
  type        = string
}

# ============================================================================
# EKS Cluster Configuration
# ============================================================================

variable "create_eks_cluster" {
  description = "Whether to create a new EKS cluster or use an existing one"
  type        = bool
  default     = true
}

variable "eks_cluster_name" {
  description = "Name of the EKS cluster"
  type        = string
  default     = "octopus-workers"
}

variable "eks_cluster_version" {
  description = "Kubernetes version for the EKS cluster (Auto Mode requires 1.29+)"
  type        = string
  default     = "1.31"
}

# ============================================================================
# OIDC Provider Configuration
# ============================================================================

variable "create_oidc_provider_for_existing" {
  description = "Whether to create OIDC provider when using existing cluster (only applies if create_eks_cluster = false)"
  type        = bool
  default     = false
}

variable "existing_oidc_provider_arn" {
  description = "ARN of existing OIDC provider (required if create_eks_cluster = false and create_oidc_provider_for_existing = false)"
  type        = string
  default     = ""
}

# ============================================================================
# VPC and Networking
# ============================================================================

variable "vpc_id" {
  description = "VPC ID where EKS cluster will be deployed (required if creating cluster)"
  type        = string
}

variable "subnet_ids" {
  description = "List of subnet IDs for EKS cluster (min 2 in different AZs, recommended 3)"
  type        = list(string)
}

# ============================================================================
# IAM Configuration
# ============================================================================

variable "oidc_role_arn" {
  description = "ARN of the IAM role that Octopus will assume for ECS operations"
  type        = string
}

variable "create_worker_sa_role" {
  description = "Whether to create a new IAM role for worker service account or use existing"
  type        = bool
  default     = false
}

variable "worker_sa_role_arn" {
  description = "ARN of existing IAM role for worker service account (required if create_worker_sa_role = false)"
  type        = string
  default     = ""
}

variable "worker_sa_role_name" {
  description = "Name for the new IAM role for worker service account (only used if create_worker_sa_role = true)"
  type        = string
  default     = "octopus-worker-sa-role"
}

# ============================================================================
# Octopus Deploy Configuration
# ============================================================================

variable "octopus_server_url" {
  description = "Full URL of the Octopus Deploy server (e.g., https://your-instance.octopus.app)"
  type        = string
}

variable "octopus_polling_url" {
  description = "Polling URL of the Octopus Deploy server (e.g., https://polling.your-instance.octopus.app)"
  type        = string
}

variable "octopus_api_key" {
  description = "Octopus Deploy API key for authentication"
  type        = string
  sensitive   = true
}

variable "octopus_space_name" {
  description = "Name of the Octopus Deploy space"
  type        = string
  default     = "Default"
}

variable "octopus_worker_pool_name" {
  description = "Name of the Octopus worker pool"
  type        = string
  default     = "EKS Auto Mode Workers"
}

variable "create_worker_pool" {
  description = "Whether to create the worker pool if it doesn't exist"
  type        = bool
  default     = true
}

variable "octopus_worker_count" {
  description = "Number of worker pod replicas to deploy"
  type        = number
  default     = 2
}

variable "oidc_account_name" {
  description = "Name of the AWS OIDC account in Octopus Deploy"
  type        = string
  default     = "sales-demo-oidc"
}

# ============================================================================
# NFS CSI Driver Configuration
# ============================================================================

variable "install_nfs_csi_driver" {
  description = "Whether to install the NFS CSI driver for shared storage"
  type        = bool
  default     = true
}

# ============================================================================
# EFS Configuration
# ============================================================================

variable "create_efs" {
  description = "Whether to create an AWS EFS file system for NFS storage"
  type        = bool
  default     = true
}

variable "efs_performance_mode" {
  description = "EFS performance mode: generalPurpose (7k IOPS) or maxIO (500k+ IOPS)"
  type        = string
  default     = "generalPurpose"
  
  validation {
    condition     = contains(["generalPurpose", "maxIO"], var.efs_performance_mode)
    error_message = "Performance mode must be either 'generalPurpose' or 'maxIO'."
  }
}

variable "efs_throughput_mode" {
  description = "EFS throughput mode: bursting, provisioned, or elastic (recommended)"
  type        = string
  default     = "elastic"
  
  validation {
    condition     = contains(["bursting", "provisioned", "elastic"], var.efs_throughput_mode)
    error_message = "Throughput mode must be 'bursting', 'provisioned', or 'elastic'."
  }
}

variable "efs_provisioned_throughput_in_mibps" {
  description = "Provisioned throughput in MiB/s (only used when efs_throughput_mode = provisioned)"
  type        = number
  default     = null
}

variable "enable_efs_lifecycle_policy" {
  description = "Whether to enable EFS lifecycle policy to transition files to Infrequent Access storage"
  type        = bool
  default     = true
}

variable "efs_transition_to_ia" {
  description = "Number of days after which files transition to Infrequent Access storage"
  type        = string
  default     = "AFTER_30_DAYS"
  
  validation {
    condition     = contains(["AFTER_7_DAYS", "AFTER_14_DAYS", "AFTER_30_DAYS", "AFTER_60_DAYS", "AFTER_90_DAYS"], var.efs_transition_to_ia)
    error_message = "Must be one of: AFTER_7_DAYS, AFTER_14_DAYS, AFTER_30_DAYS, AFTER_60_DAYS, AFTER_90_DAYS."
  }
}

# ============================================================================
# NFS Server Configuration
# ============================================================================

variable "nfs_server" {
  description = "NFS server address (EFS DNS name or IP). Leave empty to use created EFS automatically."
  type        = string
  default     = ""
}

variable "nfs_share_path" {
  description = "NFS share path (e.g., / for EFS root, or /exports/path for traditional NFS)"
  type        = string
  default     = "/"
}

# ============================================================================
# StorageClass Configuration
# ============================================================================

variable "create_nfs_storage_class" {
  description = "Whether to create a Kubernetes StorageClass for NFS"
  type        = bool
  default     = true
}

variable "nfs_storage_class_name" {
  description = "Name of the NFS StorageClass"
  type        = string
  default     = "nfs-csi-storageclass"
}

variable "nfs_storage_class_is_default" {
  description = "Whether to set the NFS StorageClass as the default StorageClass for the cluster"
  type        = bool
  default     = true
}