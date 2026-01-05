# Input variables for Octopus Kubernetes Agent
# Deployment target agent with Kubernetes monitoring

# ============================================================================
# Agent Installation Control
# ============================================================================

variable "install_octopus_agent" {
  description = "Whether to install the Octopus Kubernetes Agent as a deployment target"
  type        = bool
  default     = false
}

# ============================================================================
# Agent Basic Configuration
# ============================================================================

variable "octopus_agent_name" {
  description = "Name of the Octopus agent deployment target. Defaults to EKS cluster name if not provided."
  type        = string
  default     = ""
}

locals {
  # Use provided agent name, or default to cluster name
  agent_name = var.octopus_agent_name != "" ? var.octopus_agent_name : local.cluster_name
}

variable "octopus_agent_namespace" {
  description = "Kubernetes namespace for the Octopus agent"
  type        = string
  default     = "octopus-agent"
}

# Note: Bearer token is no longer required
# The agent now uses the octopus_api_key (from main variables) stored in a Kubernetes secret
# The secret is automatically created and referenced in the Helm installation

# ============================================================================
# Agent Deployment Target Configuration
# ============================================================================

variable "octopus_agent_environments" {
  description = "List of Octopus environments the agent should be assigned to"
  type        = list(string)
  default     = ["development", "test", "production"]
}

variable "octopus_agent_tags" {
  description = "List of tags to apply to the agent deployment target"
  type        = list(string)
  default     = []
}

variable "octopus_agent_default_namespace" {
  description = "Default Kubernetes namespace for deployments via this agent"
  type        = string
  default     = "octopus"
}

# ============================================================================
# Kubernetes Monitor Configuration
# ============================================================================

variable "octopus_agent_k8s_monitor_enabled" {
  description = "Enable Kubernetes monitoring for the agent"
  type        = bool
  default     = true
}

variable "octopus_agent_k8s_monitor_grpc_url" {
  description = "gRPC URL for Kubernetes monitor (format: grpc://hostname:port)"
  type        = string
  default     = ""
}

# Note: Monitor token is no longer required as a separate variable
# The agent now uses the octopus_api_key (from main variables) for monitor authentication

# ============================================================================
# Agent IAM Configuration
# ============================================================================

variable "create_agent_sa_role" {
  description = "Whether to create a new IAM role for agent service account or use existing"
  type        = bool
  default     = false
}

variable "agent_sa_role_name" {
  description = "Name for the IAM role for agent service account (only used if create_agent_sa_role = true)"
  type        = string
  default     = "octopus-agent-sa-role"
}

variable "agent_sa_role_arn" {
  description = "ARN of existing IAM role for agent service account (used if create_agent_sa_role = false)"
  type        = string
  default     = ""
}

# ============================================================================
# Agent Resource Configuration
# ============================================================================

variable "octopus_agent_cpu_request" {
  description = "CPU request for agent pod"
  type        = string
  default     = "100m"
}

variable "octopus_agent_memory_request" {
  description = "Memory request for agent pod"
  type        = string
  default     = "128Mi"
}

variable "octopus_agent_cpu_limit" {
  description = "CPU limit for agent pod"
  type        = string
  default     = "500m"
}

variable "octopus_agent_memory_limit" {
  description = "Memory limit for agent pod"
  type        = string
  default     = "512Mi"
}