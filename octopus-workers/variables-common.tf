# Common variables used across the project
# These are general-purpose variables for tagging and organization

variable "environment" {
  description = "Environment name (e.g., dev, staging, prod)"
  type        = string
  default     = "prod"
  
  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "Environment must be one of: dev, staging, prod."
  }
}

variable "owner_email" {
  description = "Email address of the owner/team responsible for these resources"
  type        = string
  default     = ""
}

variable "project_name" {
  description = "Project name for resource naming and tagging"
  type        = string
  default     = "octopus-workers"
}

variable "cost_center" {
  description = "Cost center or billing code for resources"
  type        = string
  default     = ""
}

variable "tags" {
  description = "Additional tags to apply to all resources"
  type        = map(string)
  default     = {}
}

# Common locals for consistent resource naming
locals {
  common_tags = merge(
    {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "Terraform"
      Owner       = var.owner_email
    },
    var.cost_center != "" ? { CostCenter = var.cost_center } : {},
    var.tags
  )

  # Naming prefix for resources
  name_prefix = "${var.project_name}-${var.environment}"
}