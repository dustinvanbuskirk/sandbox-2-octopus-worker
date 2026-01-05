# ArgoCD Installation Variables
# Variables for optional ArgoCD installation

# ============================================================================
# ArgoCD Installation Control
# ============================================================================

variable "install_argocd" {
  description = "Whether to install ArgoCD for GitOps workflows"
  type        = bool
  default     = false
}

variable "argocd_chart_version" {
  description = "Version of the ArgoCD Helm chart to install"
  type        = string
  default     = "7.7.9"
}

variable "argocd_namespace" {
  description = "Kubernetes namespace for ArgoCD installation"
  type        = string
  default     = "argocd"
}

# ============================================================================
# ArgoCD Server Configuration
# ============================================================================

variable "argocd_domain" {
  description = "Domain name for ArgoCD server (e.g., argocd.example.com)"
  type        = string
  default     = "argocd.local"
}

variable "argocd_server_service_type" {
  description = "Kubernetes service type for ArgoCD server (ClusterIP, NodePort, LoadBalancer)"
  type        = string
  default     = "LoadBalancer"

  validation {
    condition     = contains(["ClusterIP", "NodePort", "LoadBalancer"], var.argocd_server_service_type)
    error_message = "Service type must be one of: ClusterIP, NodePort, LoadBalancer."
  }
}

variable "argocd_server_insecure" {
  description = "Run ArgoCD server in insecure mode (disable TLS)"
  type        = bool
  default     = false
}

# ============================================================================
# ArgoCD High Availability Configuration
# ============================================================================

variable "argocd_redis_ha_enabled" {
  description = "Enable Redis HA for ArgoCD (recommended for production)"
  type        = bool
  default     = false
}

variable "argocd_controller_replicas" {
  description = "Number of ArgoCD controller replicas"
  type        = number
  default     = 1
}

variable "argocd_server_replicas" {
  description = "Number of ArgoCD server replicas"
  type        = number
  default     = 1
}

variable "argocd_repo_server_replicas" {
  description = "Number of ArgoCD repo server replicas"
  type        = number
  default     = 1
}

variable "argocd_applicationset_replicas" {
  description = "Number of ArgoCD ApplicationSet controller replicas"
  type        = number
  default     = 1
}

# ============================================================================
# ArgoCD Metrics Configuration
# ============================================================================

variable "argocd_metrics_enabled" {
  description = "Enable Prometheus metrics for ArgoCD components"
  type        = bool
  default     = true
}

# ============================================================================
# ArgoCD Resource Configuration
# ============================================================================

variable "argocd_server_resources_requests_cpu" {
  description = "CPU request for ArgoCD server (e.g., 100m, 250m, 500m)"
  type        = string
  default     = "250m"
}

variable "argocd_server_resources_requests_memory" {
  description = "Memory request for ArgoCD server (e.g., 128Mi, 256Mi, 512Mi)"
  type        = string
  default     = "256Mi"
}

variable "argocd_server_resources_limits_cpu" {
  description = "CPU limit for ArgoCD server (e.g., 500m, 1000m)"
  type        = string
  default     = "500m"
}

variable "argocd_server_resources_limits_memory" {
  description = "Memory limit for ArgoCD server (e.g., 512Mi, 1Gi)"
  type        = string
  default     = "512Mi"
}

# ============================================================================
# ArgoCD Custom Values
# ============================================================================

variable "argocd_values_file" {
  description = "Path to custom values file for ArgoCD Helm chart (optional)"
  type        = string
  default     = ""
}

# ============================================================================
# ArgoCD IRSA (IAM Roles for Service Accounts) Configuration
# ============================================================================

variable "create_argocd_irsa_role" {
  description = "Whether to create an IAM role for ArgoCD service account (for AWS integrations)"
  type        = bool
  default     = false
}

variable "argocd_irsa_role_name" {
  description = "Name for the ArgoCD IRSA role"
  type        = string
  default     = "argocd-server-role"
}

variable "argocd_enable_ecr_access" {
  description = "Enable ECR access for ArgoCD (allows pulling images from ECR)"
  type        = bool
  default     = false
}

# ============================================================================
# ArgoCD Gateway User Configuration
# ============================================================================

variable "create_argocd_gateway_user" {
  description = "Whether to create an ArgoCD user for the Octopus Gateway with API access"
  type        = bool
  default     = false
}

variable "argocd_gateway_username" {
  description = "Username for the ArgoCD Gateway user"
  type        = string
  default     = "octopus-gateway"
}