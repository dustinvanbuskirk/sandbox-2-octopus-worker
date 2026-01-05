# ArgoCD Outputs
# Output values for ArgoCD installation

# ============================================================================
# ArgoCD Installation Outputs
# ============================================================================

output "argocd_installed" {
  description = "Whether ArgoCD was installed"
  value       = var.install_argocd
}

output "argocd_namespace" {
  description = "Kubernetes namespace where ArgoCD is installed"
  value       = var.install_argocd ? var.argocd_namespace : ""
}

output "argocd_chart_version" {
  description = "Version of ArgoCD Helm chart installed"
  value       = var.install_argocd ? var.argocd_chart_version : ""
}

# ============================================================================
# ArgoCD Access Information
# ============================================================================

output "argocd_server_url" {
  description = "ArgoCD server URL (depends on service type)"
  value       = var.install_argocd ? "https://${var.argocd_domain}" : ""
}

output "argocd_initial_admin_password" {
  description = "Initial admin password for ArgoCD (auto-generated)"
  value       = var.install_argocd ? data.kubernetes_secret.argocd_initial_admin_secret[0].data["password"] : ""
  sensitive   = true
}

output "argocd_admin_username" {
  description = "ArgoCD admin username"
  value       = var.install_argocd ? "admin" : ""
}

# ============================================================================
# ArgoCD Service Information
# ============================================================================

output "argocd_service_type" {
  description = "Kubernetes service type for ArgoCD server"
  value       = var.install_argocd ? var.argocd_server_service_type : ""
}

# ============================================================================
# ArgoCD IRSA Configuration
# ============================================================================

output "argocd_irsa_role_arn" {
  description = "ARN of the IAM role for ArgoCD service account (if created)"
  value       = var.install_argocd && var.create_argocd_irsa_role ? aws_iam_role.argocd_sa[0].arn : ""
}

output "argocd_irsa_role_name" {
  description = "Name of the IAM role for ArgoCD service account (if created)"
  value       = var.install_argocd && var.create_argocd_irsa_role ? aws_iam_role.argocd_sa[0].name : ""
}

# ============================================================================
# ArgoCD Access Commands
# ============================================================================

output "argocd_get_password_command" {
  description = "Command to retrieve ArgoCD admin password"
  value       = var.install_argocd ? "kubectl -n ${var.argocd_namespace} get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d" : ""
}

output "argocd_port_forward_command" {
  description = "Command to port-forward to ArgoCD server (if using ClusterIP)"
  value       = var.install_argocd ? "kubectl port-forward svc/argocd-server -n ${var.argocd_namespace} 8080:443" : ""
}

output "argocd_cli_login_command" {
  description = "Command to login to ArgoCD using CLI (after port-forwarding)"
  value       = var.install_argocd ? "argocd login localhost:8080 --username admin --password $$(kubectl -n ${var.argocd_namespace} get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d) --insecure" : ""
}

# ============================================================================
# ArgoCD LoadBalancer Information
# ============================================================================

output "argocd_get_loadbalancer_command" {
  description = "Command to get LoadBalancer URL (if service type is LoadBalancer)"
  value       = var.install_argocd && var.argocd_server_service_type == "LoadBalancer" ? "kubectl get svc argocd-server -n ${var.argocd_namespace} -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'" : ""
}

# ============================================================================
# ArgoCD Verification Commands
# ============================================================================

output "verify_argocd_installation" {
  description = "Commands to verify ArgoCD installation"
  value       = var.install_argocd ? (<<-EOT
    # Check ArgoCD pods
    kubectl get pods -n ${var.argocd_namespace}
    
    # Check ArgoCD service
    kubectl get svc -n ${var.argocd_namespace}
    
    # Get initial admin password
    kubectl -n ${var.argocd_namespace} get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d && echo
    %{if var.argocd_server_service_type == "LoadBalancer"}
    
    # Get LoadBalancer URL
    kubectl get svc argocd-server -n ${var.argocd_namespace} -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' && echo
    %{endif}
    %{if var.argocd_server_service_type == "ClusterIP"}
    
    # Port-forward to access ArgoCD UI
    kubectl port-forward svc/argocd-server -n ${var.argocd_namespace} 8080:443
    %{endif}
  EOT 
  ) : ""
}

# ============================================================================
# ArgoCD Configuration Summary
# ============================================================================

output "argocd_configuration" {
  description = "Summary of ArgoCD configuration"
  value = var.install_argocd ? {
    namespace        = var.argocd_namespace
    chart_version    = var.argocd_chart_version
    service_type     = var.argocd_server_service_type
    domain           = var.argocd_domain
    redis_ha_enabled = var.argocd_redis_ha_enabled
    replicas = {
      controller     = var.argocd_controller_replicas
      server         = var.argocd_server_replicas
      repo_server    = var.argocd_repo_server_replicas
      applicationset = var.argocd_applicationset_replicas
    }
    metrics_enabled = var.argocd_metrics_enabled
    irsa_enabled    = var.create_argocd_irsa_role
    ecr_access      = var.argocd_enable_ecr_access
  } : null
}

# ============================================================================
# ArgoCD Connection Info File
# ============================================================================

output "argocd_connection_info_file" {
  description = "Path to the ArgoCD connection information file"
  value       = var.install_argocd ? local_file.argocd_connection_info[0].filename : ""
}

# ============================================================================
# ArgoCD Gateway User Outputs
# ============================================================================

output "argocd_gateway_user_created" {
  description = "Whether the ArgoCD gateway user was created"
  value       = var.install_argocd && var.create_argocd_gateway_user
}

output "argocd_gateway_username" {
  description = "Username for the ArgoCD gateway user"
  value       = var.install_argocd && var.create_argocd_gateway_user ? var.argocd_gateway_username : ""
}

output "argocd_gateway_token" {
  description = "JWT token for the ArgoCD gateway user (sensitive)"
  value       = var.install_argocd && var.create_argocd_gateway_user ? trimspace(data.local_file.argocd_gateway_token[0].content) : ""
  sensitive   = true
}

output "argocd_gateway_token_file" {
  description = "Path to file containing the ArgoCD gateway token"
  value       = var.install_argocd && var.create_argocd_gateway_user ? "${path.module}/argocd-gateway-token-${local.cluster_name}.txt" : ""
}

output "argocd_gateway_connection_info" {
  description = "Connection information for Octopus Gateway to ArgoCD"
  value = var.install_argocd && var.create_argocd_gateway_user ? {
    argocd_url  = var.argocd_create_ingress ? "https://${local.argocd_fqdn}" : "https://${var.argocd_domain}"
    username    = var.argocd_gateway_username
    token_file  = "${path.module}/argocd-gateway-token-${local.cluster_name}.txt"
  } : null
}

# ============================================================================
# ArgoCD Gateway Readiness Test
# ============================================================================

output "test_argocd_gateway_readiness" {
  description = "Command to test ArgoCD connectivity before installing Octopus Gateway"
  value = var.install_argocd && var.create_argocd_gateway_user ? (
    "ARGOCD_AUTH_TOKEN=$(terraform output -raw argocd_gateway_token) ./test-argocd-grpc.sh ${var.argocd_create_ingress ? local.argocd_fqdn : var.argocd_domain}"
  ) : ""
}

output "test_argocd_gateway_readiness_with_args" {
  description = "Command to test ArgoCD connectivity with explicit arguments"
  value = var.install_argocd && var.create_argocd_gateway_user ? (
    "./test-argocd-grpc.sh ${var.argocd_create_ingress ? local.argocd_fqdn : var.argocd_domain} $(terraform output -raw argocd_gateway_token)"
  ) : ""
}