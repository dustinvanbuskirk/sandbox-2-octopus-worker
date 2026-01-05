# ArgoCD Ingress Variables
# Variables for ArgoCD ALB Ingress with Route53 and ACM

# ============================================================================
# Ingress Control
# ============================================================================

variable "argocd_create_ingress" {
  description = "Whether to create an ALB Ingress for ArgoCD (requires AWS Load Balancer Controller)"
  type        = bool
  default     = false
}

# ============================================================================
# Route53 Configuration
# ============================================================================

variable "argocd_route53_zone_name" {
  description = "Route53 hosted zone name for ArgoCD domain (e.g., example.com)"
  type        = string
  default     = ""
}

variable "argocd_ingress_subdomain" {
  description = "Subdomain for ArgoCD (e.g., 'argocd' for argocd.example.com). Leave empty to use root domain."
  type        = string
  default     = "argocd"
}

variable "argocd_create_route53_record" {
  description = "Whether to create a Route53 record for the ArgoCD ingress"
  type        = bool
  default     = true
}

# ============================================================================
# ACM Certificate Configuration
# ============================================================================

variable "argocd_create_certificate" {
  description = "Whether to create a new ACM certificate for ArgoCD"
  type        = bool
  default     = true
}

variable "argocd_existing_certificate_arn" {
  description = "ARN of existing ACM certificate to use (only if argocd_create_certificate = false)"
  type        = string
  default     = ""
}

variable "argocd_certificate_san_domains" {
  description = "Additional Subject Alternative Names (SANs) for the certificate"
  type        = list(string)
  default     = []
}

# ============================================================================
# ALB Configuration
# ============================================================================

variable "argocd_ingress_scheme" {
  description = "ALB scheme: internet-facing or internal"
  type        = string
  default     = "internet-facing"

  validation {
    condition     = contains(["internet-facing", "internal"], var.argocd_ingress_scheme)
    error_message = "Ingress scheme must be either 'internet-facing' or 'internal'."
  }
}

variable "argocd_alb_protocol_version" {
  description = "ALB backend protocol version: HTTP1 or HTTP2 (note: ArgoCD requires HTTP/1.1 for gRPC)"
  type        = string
  default     = "HTTP1"

  validation {
    condition     = contains(["HTTP1", "HTTP2", "GRPC"], var.argocd_alb_protocol_version)
    error_message = "Protocol version must be one of: HTTP1, HTTP2, or GRPC."
  }
}

variable "argocd_alb_hosted_zone_id" {
  description = "Route53 hosted zone ID for ALB (varies by region). See: https://docs.aws.amazon.com/general/latest/gr/elb.html"
  type        = string
  default     = "Z35SXDOTRQ7X7K" # us-east-1 default
}

variable "argocd_ingress_annotations" {
  description = "Additional annotations for the ArgoCD ingress"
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