# ArgoCD Ingress Variables
# Variables for ArgoCD ALB Ingress with Shared ALB and External DNS
# Note: Domain, certificate, and shared ALB config are in variables-domain-certificate.tf

# ============================================================================
# Ingress Control
# ============================================================================

variable "argocd_create_ingress" {
  description = "Whether to create an ALB Ingress for ArgoCD (requires AWS Load Balancer Controller)"
  type        = bool
  default     = false
}

variable "argocd_ingress_subdomain" {
  description = "Subdomain for ArgoCD within cluster domain (e.g., 'argocd' for argocd.{cluster-domain}). Defaults to 'argocd' if empty."
  type        = string
  default     = "argocd"
}

variable "argocd_ingress_annotations" {
  description = "Additional annotations for the ArgoCD ingress (beyond shared ALB configuration)"
  type        = map(string)
  default     = {}
}

# ============================================================================
# AWS Load Balancer Controller Configuration
# ============================================================================

variable "argocd_install_alb_controller" {
  description = "Whether to install AWS Load Balancer Controller (required for ALB ingress)"
  type        = bool
  default     = true
}

variable "argocd_alb_controller_version" {
  description = "Version of AWS Load Balancer Controller Helm chart"
  type        = string
  default     = "1.8.1"
}

variable "argocd_create_alb_controller_role" {
  description = "Whether to create IAM role for AWS Load Balancer Controller"
  type        = bool
  default     = true
}

variable "argocd_existing_alb_controller_role_arn" {
  description = "ARN of existing IAM role for AWS Load Balancer Controller (only if argocd_create_alb_controller_role = false)"
  type        = string
  default     = ""
}

variable "argocd_create_alb_controller_policy" {
  description = "Whether to create the IAM policy for AWS Load Balancer Controller (set to false if policy already exists)"
  type        = bool
  default     = true
}