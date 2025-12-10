# Terraform version constraints
# This file specifies the required Terraform version and provider versions

terraform {
  # Require Terraform version 1.0 or higher
  required_version = ">= 1.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.23"
    }
    
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.11"
    }
    
    octopusdeploy = {
      source  = "OctopusDeploy/octopusdeploy"
      version = "~> 1.5"
    }
    
    time = {
      source  = "hashicorp/time"
      version = "~> 0.9"
    }
  }

  # Optional: Configure remote state backend
  # Uncomment and configure for team collaboration
  
  # backend "s3" {
  #   bucket         = "my-terraform-state-bucket"
  #   key            = "octopus-workers/terraform.tfstate"
  #   region         = "us-east-1"
  #   encrypt        = true
  #   dynamodb_table = "terraform-state-lock"
  # }
  
  # Or use Terraform Cloud
  # cloud {
  #   organization = "my-org"
  #   workspaces {
  #     name = "octopus-workers"
  #   }
  # }
}