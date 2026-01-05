# Output values for Octopus Kubernetes Agent

# ============================================================================
# Agent Installation Status
# ============================================================================

output "octopus_agent_installed" {
  description = "Whether the Octopus agent was installed"
  value       = var.install_octopus_agent
}

output "octopus_agent_name" {
  description = "Name of the Octopus agent deployment target"
  value       = var.install_octopus_agent ? local.agent_name : "Not installed"
}

output "octopus_agent_namespace" {
  description = "Kubernetes namespace where the agent is deployed"
  value       = var.install_octopus_agent ? kubernetes_namespace.octopus_agent[0].metadata[0].name : "Not installed"
}

# ============================================================================
# Agent Configuration
# ============================================================================

output "octopus_agent_environments" {
  description = "Octopus environments assigned to the agent"
  value       = var.install_octopus_agent ? var.octopus_agent_environments : []
}

output "octopus_agent_tags" {
  description = "Tags applied to the agent deployment target"
  value       = var.install_octopus_agent ? var.octopus_agent_tags : []
}

output "octopus_agent_default_namespace" {
  description = "Default namespace for deployments via this agent"
  value       = var.install_octopus_agent ? var.octopus_agent_default_namespace : "Not installed"
}

output "octopus_agent_k8s_monitor_enabled" {
  description = "Whether Kubernetes monitoring is enabled for the agent"
  value       = var.install_octopus_agent ? var.octopus_agent_k8s_monitor_enabled : false
}

# ============================================================================
# Agent IAM Configuration
# ============================================================================

output "agent_sa_role_arn" {
  description = "ARN of the IAM role for agent service account"
  value       = var.install_octopus_agent && var.create_agent_sa_role ? aws_iam_role.octopus_agent_sa[0].arn : (var.agent_sa_role_arn != "" ? var.agent_sa_role_arn : "Not configured")
}

output "agent_sa_role_name" {
  description = "Name of the IAM role for agent service account"
  value       = var.install_octopus_agent && var.create_agent_sa_role ? aws_iam_role.octopus_agent_sa[0].name : "Using existing or not configured"
}

# ============================================================================
# Verification Commands
# ============================================================================

output "verify_agent" {
  description = "Command to verify agent pod is running"
  value       = var.install_octopus_agent ? "kubectl get pods -n ${var.octopus_agent_namespace}" : "Agent not installed"
}

output "verify_agent_logs" {
  description = "Command to view agent logs"
  value       = var.install_octopus_agent ? "kubectl logs -n ${var.octopus_agent_namespace} -l app=tentacle" : "Agent not installed"
}

output "verify_agent_status" {
  description = "Command to check agent status in Octopus"
  value       = var.install_octopus_agent ? "Check Infrastructure -> Deployment Targets in Octopus UI" : "Agent not installed"
}

# ============================================================================
# Agent Configuration Summary
# ============================================================================

output "agent_configuration" {
  description = "Summary of agent configuration"
  value = var.install_octopus_agent ? {
    name                      = local.agent_name
    namespace                 = var.octopus_agent_namespace
    environments              = var.octopus_agent_environments
    tags                      = var.octopus_agent_tags
    default_namespace         = var.octopus_agent_default_namespace
    k8s_monitor_enabled       = var.octopus_agent_k8s_monitor_enabled
    irsa_role_arn            = var.create_agent_sa_role ? aws_iam_role.octopus_agent_sa[0].arn : var.agent_sa_role_arn
    resource_requests = {
      cpu    = var.octopus_agent_cpu_request
      memory = var.octopus_agent_memory_request
    }
    resource_limits = {
      cpu    = var.octopus_agent_cpu_limit
      memory = var.octopus_agent_memory_limit
    }
  } : null
}

# ============================================================================
# Agent Setup Instructions - Simple Reference
# ============================================================================

output "agent_setup_instructions" {
  description = "Quick reference for agent setup"
  value       = var.install_octopus_agent ? "Agent installed. Run: terraform output agent_setup_details" : "Agent not installed"
}

output "agent_setup_details" {
  description = "Detailed setup instructions for the Octopus agent"
  value = var.install_octopus_agent ? join("\n", [
    "==========================================",
    "Octopus Kubernetes Agent Setup",
    "==========================================",
    "",
    "Agent Details:",
    "- Name: ${local.agent_name}",
    "- Namespace: ${var.octopus_agent_namespace}",
    "- Space: ${var.octopus_space_name}",
    "",
    "Deployment Target Configuration:",
    "- Environments: ${join(", ", var.octopus_agent_environments)}",
    "- Tags: ${length(var.octopus_agent_tags) > 0 ? join(", ", var.octopus_agent_tags) : "None"}",
    "- Default Namespace: ${var.octopus_agent_default_namespace}",
    "",
    "Kubernetes Monitoring:",
    "- Enabled: ${var.octopus_agent_k8s_monitor_enabled}",
    var.octopus_agent_k8s_monitor_enabled ? "- Monitor Name: ${local.agent_name}" : "",
    "",
    "IAM Configuration:",
    "- Service Account Role: ${var.create_agent_sa_role ? aws_iam_role.octopus_agent_sa[0].arn : (var.agent_sa_role_arn != "" ? var.agent_sa_role_arn : "Not configured")}",
    "",
    "API Key Secret:",
    "- Managed by Helm chart automatically",
    "- Namespace: ${var.octopus_agent_namespace}",
    "",
    "Verification Steps:",
    "==========================================",
    "",
    "1. Check agent pod status:",
    "   kubectl get pods -n ${var.octopus_agent_namespace}",
    "",
    "2. View agent logs:",
    "   kubectl logs -n ${var.octopus_agent_namespace} -l app=tentacle",
    "",
    "3. Check service account:",
    "   kubectl get sa octopus-agent -n ${var.octopus_agent_namespace} -o yaml",
    "",
    "4. View Helm-managed secrets:",
    "   kubectl get secrets -n ${var.octopus_agent_namespace}",
    "",
    "5. Verify in Octopus UI:",
    "   Infrastructure -> Deployment Targets",
    "   Look for: ${local.agent_name}",
    "",
    "6. Test deployment:",
    "   - Create a deployment project targeting: ${join(", ", var.octopus_agent_environments)}",
    "   - Use tags: ${length(var.octopus_agent_tags) > 0 ? join(", ", var.octopus_agent_tags) : "N/A"}",
    "",
    var.octopus_agent_k8s_monitor_enabled ? "7. Verify Kubernetes Monitor:\n   Operations -> Kubernetes Resources\n   Look for cluster: ${local.agent_name}\n" : "",
    "Troubleshooting:",
    "==========================================",
    "",
    "If agent doesn't appear in Octopus:",
    "- Check bearer token is valid",
    "- Verify connectivity to: ${var.octopus_polling_url}",
    "",
    "If deployments fail:",
    "- Check IRSA role trust policy",
    "- Verify role: ${var.oidc_role_arn}",
    "- Ensure namespace exists: ${var.octopus_agent_default_namespace}",
    "",
    "If Kubernetes monitor not working:",
    "- Verify gRPC URL: ${var.octopus_agent_k8s_monitor_grpc_url}",
    "- Check API key has correct permissions",
    "- Review monitor logs in agent pod",
    "",
    "=========================================="
  ]) : "Agent not installed"
}

# ============================================================================
# Agent Bearer Token Management
# ============================================================================

output "agent_api_key_info" {
  description = "Information about agent API key management"
  value = var.install_octopus_agent ? join("\n", [
    "API Key Authentication:",
    "==========================================",
    "",
    "The agent uses your Octopus API key for authentication.",
    "",
    "API Key Storage:",
    "- Helm chart creates and manages the secret automatically",
    "- Secret name: Generated by Helm chart",
    "- Namespace: ${var.octopus_agent_namespace}",
    "",
    "To view Helm-managed secrets:",
    "kubectl get secrets -n ${var.octopus_agent_namespace} -l app.kubernetes.io/instance=${local.agent_name}",
    "",
    "To rotate the API key:",
    "1. Generate new API key in Octopus UI",
    "   Profile -> My API Keys",
    "2. Update terraform.tfvars with new key",
    "3. Run: terraform apply",
    "4. Helm will update the secret and restart the agent",
    "",
    "Security Notes:",
    "- API key is base64 encoded in the secret by Helm",
    "- Secret is managed by Helm lifecycle",
    "- Rotate API keys periodically",
    "- Never commit API keys to version control",
    "- Use service accounts with least privilege",
    "",
    "=========================================="
  ]) : "Agent not installed"
}