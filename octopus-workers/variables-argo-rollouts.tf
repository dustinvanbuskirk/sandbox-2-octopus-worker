# Argo Rollouts Installation Variables
# Variables for optional Argo Rollouts installation

# ============================================================================
# Argo Rollouts Installation Control
# ============================================================================

variable "install_argo_rollouts" {
  description = "Whether to install Argo Rollouts for progressive delivery"
  type        = bool
  default     = false
}

variable "argo_rollouts_chart_version" {
  description = "Version of the Argo Rollouts Helm chart to install"
  type        = string
  default     = "2.37.7"
}

variable "argo_rollouts_namespace" {
  description = "Kubernetes namespace for Argo Rollouts installation"
  type        = string
  default     = "argo-rollouts"
}

# ============================================================================
# Argo Rollouts Controller Configuration
# ============================================================================

variable "argo_rollouts_controller_replicas" {
  description = "Number of Argo Rollouts controller replicas"
  type        = number
  default     = 2
}

# ============================================================================
# Argo Rollouts Metrics Configuration
# ============================================================================

variable "argo_rollouts_metrics_enabled" {
  description = "Enable Prometheus metrics for Argo Rollouts controller"
  type        = bool
  default     = true
}

variable "argo_rollouts_service_monitor_enabled" {
  description = "Enable ServiceMonitor for Prometheus Operator"
  type        = bool
  default     = false
}

# ============================================================================
# Argo Rollouts Dashboard Configuration
# ============================================================================

variable "argo_rollouts_dashboard_enabled" {
  description = "Enable Argo Rollouts dashboard (optional UI)"
  type        = bool
  default     = true
}

variable "argo_rollouts_dashboard_service_type" {
  description = "Kubernetes service type for Argo Rollouts dashboard (ClusterIP, NodePort, LoadBalancer)"
  type        = string
  default     = "ClusterIP"

  validation {
    condition     = contains(["ClusterIP", "NodePort", "LoadBalancer"], var.argo_rollouts_dashboard_service_type)
    error_message = "Service type must be one of: ClusterIP, NodePort, LoadBalancer."
  }
}

# ============================================================================
# Argo Rollouts Resource Configuration
# ============================================================================

variable "argo_rollouts_controller_resources_requests_cpu" {
  description = "CPU request for Argo Rollouts controller (e.g., 100m, 250m, 500m)"
  type        = string
  default     = "100m"
}

variable "argo_rollouts_controller_resources_requests_memory" {
  description = "Memory request for Argo Rollouts controller (e.g., 128Mi, 256Mi, 512Mi)"
  type        = string
  default     = "128Mi"
}

variable "argo_rollouts_controller_resources_limits_cpu" {
  description = "CPU limit for Argo Rollouts controller (e.g., 500m, 1000m)"
  type        = string
  default     = "500m"
}

variable "argo_rollouts_controller_resources_limits_memory" {
  description = "Memory limit for Argo Rollouts controller (e.g., 512Mi, 1Gi)"
  type        = string
  default     = "512Mi"
}

# ============================================================================
# Argo Rollouts Custom Values
# ============================================================================

variable "argo_rollouts_values_file" {
  description = "Path to custom values file for Argo Rollouts Helm chart (optional)"
  type        = string
  default     = ""
}

# ============================================================================
# Argo Rollouts IRSA (IAM Roles for Service Accounts) Configuration
# ============================================================================

variable "create_argo_rollouts_irsa_role" {
  description = "Whether to create an IAM role for Argo Rollouts service account (for AWS integrations)"
  type        = bool
  default     = false
}

variable "argo_rollouts_irsa_role_name" {
  description = "Name for the Argo Rollouts IRSA role"
  type        = string
  default     = "argo-rollouts-controller-role"
}

variable "argo_rollouts_enable_cloudwatch_access" {
  description = "Enable CloudWatch access for Argo Rollouts (for metrics-based analysis)"
  type        = bool
  default     = false
}