# ============================================================================
# Ingress Configuration Outputs
# ============================================================================

output "argocd_ingress_enabled" {
  description = "Whether ArgoCD ingress was created"
  value       = var.install_argocd && var.argocd_create_ingress
}

output "argocd_fqdn" {
  description = "Fully qualified domain name for ArgoCD"
  value       = var.install_argocd && var.argocd_create_ingress ? local.argocd_fqdn : ""
}

output "argocd_url" {
  description = "Full HTTPS URL for ArgoCD (includes ingress URL if created)"
  value       = var.install_argocd ? (var.argocd_create_ingress ? "https://${local.argocd_fqdn}" : "https://${var.argocd_domain}") : ""
}

output "argocd_uses_shared_alb" {
  description = "Whether ArgoCD uses the shared ALB group"
  value       = var.install_argocd && var.argocd_create_ingress
}

output "argocd_alb_group_name" {
  description = "ALB group name used by ArgoCD ingress"
  value       = var.install_argocd && var.argocd_create_ingress ? local.shared_alb_group_name : ""
}

output "argocd_alb_group_order" {
  description = "ALB group order for ArgoCD ingress (priority)"
  value       = var.install_argocd && var.argocd_create_ingress ? local.argocd_alb_group_order : ""
}

output "argocd_dns_managed_by" {
  description = "How ArgoCD DNS record is managed"
  value       = var.install_argocd && var.argocd_create_ingress ? (
    var.install_external_dns ? "External DNS (automatic)" : "Manual (create Route53 record yourself)"
  ) : ""
}