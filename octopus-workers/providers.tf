# Provider configurations
# This file contains all provider configurations separate from resources

# AWS Provider
provider "aws" {
  region = var.aws_region

  # Optional: Add default tags to all resources
  default_tags {
    tags = {
      Project     = "Octopus Workers"
      ManagedBy   = "Terraform"
      Environment = var.environment
      Owner       = var.owner_email
    }
  }

  # Optional: Assume a role for deployment
  # assume_role {
  #   role_arn     = "arn:aws:iam::ACCOUNT_ID:role/TerraformRole"
  #   session_name = "terraform-octopus-workers"
  # }
}

# Octopus Deploy Provider
provider "octopusdeploy" {
  address = var.octopus_server_url
  api_key = var.octopus_api_key
  
  # Optional: Set default space
  # space_id = "Spaces-1"
}

# Kubernetes Provider (configured dynamically based on EKS cluster)
provider "kubernetes" {
  host                   = local.cluster_endpoint
  cluster_ca_certificate = base64decode(local.cluster_ca)
  token                  = var.create_eks_cluster ? data.aws_eks_cluster_auth.main[0].token : data.aws_eks_cluster_auth.existing[0].token

  # Optional: Set default namespace for resources
  # default_namespace = "octopus-workers"
}

# Helm Provider (configured dynamically based on EKS cluster)
provider "helm" {
  kubernetes {
    host                   = local.cluster_endpoint
    cluster_ca_certificate = base64decode(local.cluster_ca)
    token                  = var.create_eks_cluster ? data.aws_eks_cluster_auth.main[0].token : data.aws_eks_cluster_auth.existing[0].token
  }

  # Optional: Configure Helm registry authentication
  # registry {
  #   url      = "oci://registry-1.docker.io"
  #   username = var.registry_username
  #   password = var.registry_password
  # }
}