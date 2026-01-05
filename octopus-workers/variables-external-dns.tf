# External DNS Variables
# Variables for External DNS installation and configuration

# ============================================================================
# External DNS Installation Control
# ============================================================================

variable "install_external_dns" {
  description = "Whether to install External DNS for automatic Route53 DNS management"
  type        = bool
  default     = false
}

variable "external_dns_chart_version" {
  description = "Version of the External DNS Helm chart to install"
  type        = string
  default     = "1.15.0"
}

variable "external_dns_namespace" {
  description = "Kubernetes namespace for External DNS installation"
  type        = string
  default     = "external-dns"
}

# ============================================================================
# External DNS Configuration
# ============================================================================

variable "external_dns_policy" {
  description = "External DNS policy: sync (manage all records) or upsert-only (only create/update, never delete)"
  type        = string
  default     = "sync"

  validation {
    condition     = contains(["sync", "upsert-only"], var.external_dns_policy)
    error_message = "Policy must be either 'sync' or 'upsert-only'."
  }
}

variable "external_dns_domain_filters" {
  description = "List of domains to manage DNS records for (e.g., ['example.com', 'app.example.com']). Empty list means all domains."
  type        = list(string)
  default     = []
}

variable "external_dns_zone_id_filters" {
  description = "List of Route53 hosted zone IDs to manage. Empty list means all zones accessible to the IAM role."
  type        = list(string)
  default     = []
}

variable "external_dns_txt_owner_id" {
  description = "Unique identifier for this External DNS instance (defaults to cluster name if empty)"
  type        = string
  default     = ""
}

variable "external_dns_txt_prefix" {
  description = "Prefix for TXT records used to track ownership"
  type        = string
  default     = "external-dns-"
}

variable "external_dns_sources" {
  description = "Kubernetes resources to watch for DNS annotations"
  type        = list(string)
  default     = ["service", "ingress"]
}

variable "external_dns_log_level" {
  description = "Log level for External DNS (panic, fatal, error, warn, info, debug, trace)"
  type        = string
  default     = "info"

  validation {
    condition     = contains(["panic", "fatal", "error", "warn", "info", "debug", "trace"], var.external_dns_log_level)
    error_message = "Log level must be one of: panic, fatal, error, warn, info, debug, trace."
  }
}

variable "external_dns_log_format" {
  description = "Log format for External DNS (text or json)"
  type        = string
  default     = "text"

  validation {
    condition     = contains(["text", "json"], var.external_dns_log_format)
    error_message = "Log format must be either 'text' or 'json'."
  }
}

variable "external_dns_interval" {
  description = "Interval for DNS updates (e.g., 1m, 5m, 1h)"
  type        = string
  default     = "1m"
}

variable "external_dns_trigger_loop_on_event" {
  description = "Trigger immediate reconciliation on Kubernetes events (faster updates)"
  type        = bool
  default     = true
}

variable "external_dns_dry_run" {
  description = "Run External DNS in dry-run mode (log changes without applying them)"
  type        = bool
  default     = false
}

# ============================================================================
# External DNS IAM Configuration (IRSA)
# ============================================================================

variable "create_external_dns_irsa_role" {
  description = "Whether to create IAM role for External DNS service account"
  type        = bool
  default     = true
}

variable "external_dns_irsa_role_name" {
  description = "Name for the External DNS IRSA role"
  type        = string
  default     = "external-dns-controller-role"
}

variable "external_dns_existing_role_arn" {
  description = "ARN of existing IAM role for External DNS (only used if create_external_dns_irsa_role = false)"
  type        = string
  default     = ""
}

# ============================================================================
# External DNS Resource Configuration
# ============================================================================

variable "external_dns_replica_count" {
  description = "Number of External DNS replicas"
  type        = number
  default     = 1
}

variable "external_dns_resources_requests_cpu" {
  description = "CPU request for External DNS (e.g., 10m, 50m, 100m)"
  type        = string
  default     = "10m"
}

variable "external_dns_resources_requests_memory" {
  description = "Memory request for External DNS (e.g., 50Mi, 128Mi)"
  type        = string
  default     = "50Mi"
}

variable "external_dns_resources_limits_cpu" {
  description = "CPU limit for External DNS (e.g., 100m, 200m)"
  type        = string
  default     = "100m"
}

variable "external_dns_resources_limits_memory" {
  description = "Memory limit for External DNS (e.g., 128Mi, 256Mi)"
  type        = string
  default     = "128Mi"
}

# ============================================================================
# External DNS Custom Values
# ============================================================================

variable "external_dns_values_file" {
  description = "Path to custom values file for External DNS Helm chart (optional)"
  type        = string
  default     = ""
}