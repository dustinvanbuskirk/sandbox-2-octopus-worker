# Domain and Certificate Variables
# Variables for cluster-specific domain and wildcard certificate management

# ============================================================================
# Base Domain Configuration
# ============================================================================

variable "base_domain" {
  description = "Base domain for the cluster (e.g., example.com). The cluster will use a subdomain of this."
  type        = string
  default     = ""
}

variable "cluster_subdomain" {
  description = "Subdomain for this cluster (e.g., 'dev', 'staging', 'prod'). If empty, uses cluster name. Creates: {subdomain}.{base_domain}"
  type        = string
  default     = ""
}

variable "cluster_domain_name" {
  description = "Full cluster domain name (e.g., voting-app.example.com). If set, overrides base_domain and cluster_subdomain."
  type        = string
  default     = ""
}

# ============================================================================
# Route53 Hosted Zone Configuration
# ============================================================================

variable "create_cluster_domain" {
  description = "Whether to create a new Route53 hosted zone for the cluster domain (subdomain delegation)"
  type        = bool
  default     = false
}

variable "parent_zone_id" {
  description = "Parent Route53 zone ID for NS record delegation (only used if create_cluster_domain = true)"
  type        = string
  default     = ""
}

# ============================================================================
# Certificate Configuration
# ============================================================================

variable "create_cluster_certificate" {
  description = "Whether to create a wildcard ACM certificate for the cluster domain"
  type        = bool
  default     = true
}

variable "existing_cluster_certificate_arn" {
  description = "ARN of existing wildcard certificate to use (only if create_cluster_certificate = false)"
  type        = string
  default     = ""
}

variable "additional_cert_domains" {
  description = "Additional domains to include in certificate SANs (beyond wildcard and root)"
  type        = list(string)
  default     = []
}

# ============================================================================
# Shared ALB Configuration (moved from variables-external-dns.tf)
# ============================================================================

variable "shared_alb_group_name" {
  description = "Name of the shared ALB group for all ingresses in the cluster. Defaults to '{cluster_name}-shared-alb' if not provided."
  type        = string
  default     = ""
}

variable "shared_alb_scheme" {
  description = "Scheme for shared ALB: internet-facing or internal"
  type        = string
  default     = "internet-facing"
  
  validation {
    condition     = contains(["internet-facing", "internal"], var.shared_alb_scheme)
    error_message = "Scheme must be either 'internet-facing' or 'internal'."
  }
}

variable "shared_alb_load_balancer_name" {
  description = "Custom name for the shared ALB (optional, defaults to auto-generated k8s-{group}-{hash})"
  type        = string
  default     = ""
}

variable "shared_alb_tags" {
  description = "Tags to apply to the shared ALB (comma-separated key=value pairs)"
  type        = string
  default     = ""
}

# ============================================================================
# ArgoCD Integration
# ============================================================================

variable "argocd_alb_group_order" {
  description = "Group order for ArgoCD ingress within shared ALB (lower number = higher priority). Defaults to '5' to make ArgoCD high priority."
  type        = string
  default     = "5"
}

# ============================================================================
# Ingress Template Configuration
# ============================================================================

variable "create_ingress_templates" {
  description = "Whether to create ingress template files for reference and documentation"
  type        = bool
  default     = true
}