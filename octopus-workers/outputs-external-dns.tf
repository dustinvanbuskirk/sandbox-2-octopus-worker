# External DNS Outputs
# Output values for External DNS configuration

# ============================================================================
# External DNS Installation Outputs
# ============================================================================

output "external_dns_installed" {
  description = "Whether External DNS was installed"
  value       = var.install_external_dns
}

output "external_dns_namespace" {
  description = "Kubernetes namespace where External DNS is installed"
  value       = var.install_external_dns ? var.external_dns_namespace : ""
}

output "external_dns_chart_version" {
  description = "Version of External DNS Helm chart installed"
  value       = var.install_external_dns ? var.external_dns_chart_version : ""
}

# ============================================================================
# External DNS Configuration Outputs
# ============================================================================

output "external_dns_policy" {
  description = "External DNS policy (sync or upsert-only)"
  value       = var.install_external_dns ? var.external_dns_policy : ""
}

output "external_dns_domain_filters" {
  description = "Domains managed by External DNS"
  value       = var.install_external_dns ? var.external_dns_domain_filters : []
}

output "external_dns_zone_id_filters" {
  description = "Route53 zone IDs managed by External DNS"
  value       = var.install_external_dns ? var.external_dns_zone_id_filters : []
}

output "external_dns_txt_owner_id" {
  description = "TXT owner ID for this External DNS instance"
  value       = var.install_external_dns ? (var.external_dns_txt_owner_id != "" ? var.external_dns_txt_owner_id : local.cluster_name) : ""
}

output "external_dns_sources" {
  description = "Kubernetes resources watched by External DNS"
  value       = var.install_external_dns ? var.external_dns_sources : []
}

# ============================================================================
# External DNS IAM Configuration Outputs
# ============================================================================

output "external_dns_irsa_role_arn" {
  description = "ARN of the IAM role for External DNS service account"
  value       = var.install_external_dns && var.create_external_dns_irsa_role ? aws_iam_role.external_dns[0].arn : (var.external_dns_existing_role_arn != "" ? var.external_dns_existing_role_arn : "")
}

output "external_dns_irsa_role_name" {
  description = "Name of the IAM role for External DNS service account"
  value       = var.install_external_dns && var.create_external_dns_irsa_role ? aws_iam_role.external_dns[0].name : "Using existing or not configured"
}

# ============================================================================
# Verification Commands
# ============================================================================

output "verify_external_dns_installation" {
  description = "Commands to verify External DNS installation"
  value       = var.install_external_dns ? (<<-EOT
    # Check External DNS pods
    kubectl get pods -n ${var.external_dns_namespace}
    
    # Check External DNS logs
    kubectl logs -n ${var.external_dns_namespace} -l app.kubernetes.io/name=external-dns --tail=50
    
    # Check service account annotation
    kubectl get sa external-dns -n ${var.external_dns_namespace} -o jsonpath='{.metadata.annotations.eks\.amazonaws\.com/role-arn}'
    
    # List managed DNS records (check CloudWatch logs or Route53)
    aws route53 list-resource-record-sets --hosted-zone-id <zone-id>
  EOT
  ) : ""
}

output "test_external_dns" {
  description = "Example to test External DNS functionality"
  value       = var.install_external_dns ? (<<-EOT
    # Create a test service with DNS annotation
    kubectl apply -f - <<EOF
    apiVersion: v1
    kind: Service
    metadata:
      name: test-external-dns
      namespace: default
      annotations:
        external-dns.alpha.kubernetes.io/hostname: test.${length(var.external_dns_domain_filters) > 0 ? var.external_dns_domain_filters[0] : "example.com"}
    spec:
      type: LoadBalancer
      ports:
      - port: 80
        targetPort: 80
      selector:
        app: test
    EOF
    
    # Wait for External DNS to create the record (check logs)
    kubectl logs -n ${var.external_dns_namespace} -l app.kubernetes.io/name=external-dns --follow
    
    # Verify DNS record was created
    nslookup test.${length(var.external_dns_domain_filters) > 0 ? var.external_dns_domain_filters[0] : "example.com"}
    
    # Cleanup
    kubectl delete service test-external-dns
  EOT
  ) : ""
}

# ============================================================================
# External DNS Connection Info File
# ============================================================================

output "external_dns_connection_info_file" {
  description = "Path to the External DNS connection information file"
  value       = var.install_external_dns ? local_file.external_dns_connection_info[0].filename : ""
}

# ============================================================================
# External DNS Configuration Summary
# ============================================================================

output "external_dns_configuration" {
  description = "Summary of External DNS configuration"
  value = var.install_external_dns ? {
    namespace       = var.external_dns_namespace
    chart_version   = var.external_dns_chart_version
    policy          = var.external_dns_policy
    domain_filters  = var.external_dns_domain_filters
    zone_id_filters = var.external_dns_zone_id_filters
    sources         = var.external_dns_sources
    txt_owner_id    = var.external_dns_txt_owner_id != "" ? var.external_dns_txt_owner_id : local.cluster_name
    irsa_role_arn   = var.create_external_dns_irsa_role ? aws_iam_role.external_dns[0].arn : var.external_dns_existing_role_arn
    dry_run         = var.external_dns_dry_run
    replica_count   = var.external_dns_replica_count
    log_level       = var.external_dns_log_level
    interval        = var.external_dns_interval
  } : null
}

# ============================================================================
# IAM Permissions Diagnostics
# ============================================================================

output "external_dns_iam_diagnostics" {
  description = "Commands to diagnose External DNS IAM permissions"
  value       = var.install_external_dns && var.create_external_dns_irsa_role ? (<<-EOT
    # Check IAM Role
    aws iam get-role --role-name ${aws_iam_role.external_dns[0].name}
    
    # List attached policies
    aws iam list-attached-role-policies --role-name ${aws_iam_role.external_dns[0].name}
    
    # Get policy document
    aws iam get-policy --policy-arn ${aws_iam_policy.external_dns_route53[0].arn}
    
    # Get policy version details
    aws iam get-policy-version \
      --policy-arn ${aws_iam_policy.external_dns_route53[0].arn} \
      --version-id v1
    
    # Check service account annotation
    kubectl get sa external-dns -n ${var.external_dns_namespace} -o yaml
    
    # Test from pod
    kubectl exec -n ${var.external_dns_namespace} \
      $(kubectl get pod -n ${var.external_dns_namespace} -l app.kubernetes.io/name=external-dns -o jsonpath='{.items[0].metadata.name}') \
      -- aws sts get-caller-identity
  EOT
  ) : ""
}

# ============================================================================
# External DNS Usage Examples
# ============================================================================

output "external_dns_usage_examples" {
  description = "Examples of using External DNS with Kubernetes resources"
  value       = var.install_external_dns ? (<<-EOT
    # Example 1: Service with custom hostname
    ---
    apiVersion: v1
    kind: Service
    metadata:
      name: my-app
      annotations:
        external-dns.alpha.kubernetes.io/hostname: myapp.example.com
    spec:
      type: LoadBalancer
      ports:
      - port: 80
      selector:
        app: my-app
    
    # Example 2: Ingress with automatic DNS
    ---
    apiVersion: networking.k8s.io/v1
    kind: Ingress
    metadata:
      name: my-app
      annotations:
        external-dns.alpha.kubernetes.io/hostname: myapp.example.com
    spec:
      rules:
      - host: myapp.example.com
        http:
          paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: my-app
                port:
                  number: 80
    
    # Example 3: Multiple hostnames
    ---
    apiVersion: v1
    kind: Service
    metadata:
      name: my-app
      annotations:
        external-dns.alpha.kubernetes.io/hostname: app1.example.com,app2.example.com
    spec:
      type: LoadBalancer
      ports:
      - port: 80
      selector:
        app: my-app
    
    # Example 4: TTL customization
    ---
    apiVersion: v1
    kind: Service
    metadata:
      name: my-app
      annotations:
        external-dns.alpha.kubernetes.io/hostname: myapp.example.com
        external-dns.alpha.kubernetes.io/ttl: "60"
    spec:
      type: LoadBalancer
      ports:
      - port: 80
      selector:
        app: my-app
  EOT
  ) : ""
}

# ============================================================================
# Troubleshooting Guide
# ============================================================================

output "external_dns_troubleshooting" {
  description = "Troubleshooting steps for External DNS issues"
  value       = var.install_external_dns ? (<<-EOT
    Common Issues and Solutions:
    ==========================================
    
    1. DNS records not created:
       - Check External DNS logs:
         kubectl logs -n ${var.external_dns_namespace} -l app.kubernetes.io/name=external-dns --tail=100
       - Verify service/ingress has correct annotation:
         kubectl get service <name> -o yaml | grep external-dns
       - Check IAM permissions:
         kubectl exec -n ${var.external_dns_namespace} \
           $(kubectl get pod -n ${var.external_dns_namespace} -l app.kubernetes.io/name=external-dns -o jsonpath='{.items[0].metadata.name}') \
           -- aws route53 list-hosted-zones
    
    2. Permission denied errors:
       - Verify IRSA role annotation:
         kubectl get sa external-dns -n ${var.external_dns_namespace} -o jsonpath='{.metadata.annotations.eks\.amazonaws\.com/role-arn}'
       - Check IAM role trust policy:
         aws iam get-role --role-name ${var.create_external_dns_irsa_role ? aws_iam_role.external_dns[0].name : "ROLE_NAME"}
       - Verify policy allows Route53 access:
         aws iam list-attached-role-policies --role-name ${var.create_external_dns_irsa_role ? aws_iam_role.external_dns[0].name : "ROLE_NAME"}
    
    3. Wrong hosted zone:
       - Check zone filters:
         Domain filters: ${jsonencode(var.external_dns_domain_filters)}
         Zone ID filters: ${jsonencode(var.external_dns_zone_id_filters)}
       - List available zones:
         aws route53 list-hosted-zones
    
    4. DNS records not updating:
       - Check update interval: ${var.external_dns_interval}
       - Verify TXT ownership records:
         aws route53 list-resource-record-sets --hosted-zone-id <zone-id> --query "ResourceRecordSets[?Type=='TXT']"
       - Check for TXT owner ID conflicts
    
    5. Dry-run mode enabled:
       - Current setting: ${var.external_dns_dry_run}
       - If true, changes are only logged, not applied
       - Set external_dns_dry_run = false to apply changes
    
    View External DNS dashboard:
      kubectl port-forward -n ${var.external_dns_namespace} \
        $(kubectl get pod -n ${var.external_dns_namespace} -l app.kubernetes.io/name=external-dns -o jsonpath='{.items[0].metadata.name}') \
        7979:7979
      # Metrics available at: http://localhost:7979/metrics
  EOT
  ) : ""
}