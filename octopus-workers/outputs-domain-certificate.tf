# Domain and Certificate Outputs
# Output values for cluster domain and wildcard certificate configuration

# ============================================================================
# Domain Configuration Outputs
# ============================================================================

output "cluster_domain" {
  description = "Full cluster domain name (e.g., voting-app.example.com)"
  value       = local.cluster_fqdn
}

output "cluster_wildcard_domain" {
  description = "Wildcard domain for cluster (e.g., *.voting-app.example.com)"
  value       = local.wildcard_domain
}

output "cluster_base_domain" {
  description = "Base domain for cluster"
  value       = var.base_domain
}

# ============================================================================
# Route53 Outputs
# ============================================================================

output "cluster_route53_zone_id" {
  description = "Route53 hosted zone ID for cluster domain"
  value       = local.route53_zone_id
}

output "cluster_route53_zone_name" {
  description = "Route53 hosted zone name for cluster domain"
  value       = local.route53_zone_name
}

output "cluster_route53_name_servers" {
  description = "Name servers for cluster domain (if zone was created)"
  value       = var.create_cluster_domain ? aws_route53_zone.cluster_domain[0].name_servers : []
}

output "cluster_domain_created" {
  description = "Whether a new Route53 hosted zone was created for the cluster"
  value       = var.create_cluster_domain
}

# ============================================================================
# Certificate Outputs
# ============================================================================

output "cluster_certificate_arn" {
  description = "ARN of the wildcard ACM certificate for the cluster - USE THIS IN ALL HELM CHARTS"
  value       = local.cluster_certificate_arn
}

output "cluster_certificate_status" {
  description = "Status of the cluster wildcard certificate"
  value       = var.create_cluster_certificate ? aws_acm_certificate.cluster_wildcard[0].status : "Using existing certificate"
}

output "cluster_certificate_domains" {
  description = "Domains covered by the cluster wildcard certificate"
  value = var.create_cluster_certificate ? {
    wildcard = local.wildcard_domain
    root     = local.cluster_fqdn
    sans     = local.cert_san_domains
  } : null
}

output "cluster_certificate_created" {
  description = "Whether a new wildcard certificate was created"
  value       = var.create_cluster_certificate
}

# ============================================================================
# Shared ALB Configuration Outputs
# ============================================================================

output "shared_alb_group_name" {
  description = "Name of the shared ALB group for all cluster ingresses - USE THIS IN ALL HELM CHARTS"
  value       = local.cluster_alb_group_name
}

output "shared_alb_scheme" {
  description = "Scheme for shared ALB (internet-facing or internal)"
  value       = local.cluster_alb_scheme
}

output "shared_alb_certificate_arn" {
  description = "Certificate ARN for shared ALB (same as cluster_certificate_arn) - USE THIS IN ALL HELM CHARTS"
  value       = local.cluster_certificate_arn
}

output "shared_alb_configuration" {
  description = "Complete shared ALB configuration for use in Helm charts and ingresses"
  value = {
    group_name       = local.cluster_alb_group_name
    certificate_arn  = local.cluster_certificate_arn
    scheme           = local.cluster_alb_scheme
    load_balancer_name = local.cluster_alb_name
    tags             = local.cluster_alb_tags
    cluster_domain   = local.cluster_fqdn
    wildcard_domain  = local.wildcard_domain
  }
}

# ============================================================================
# Helm Values Output
# ============================================================================

output "helm_shared_alb_values" {
  description = "Ready-to-use Helm values for applications using shared ALB"
  value       = <<-EOT
    # Helm Values for Shared ALB and External DNS
    # Save this to: shared-alb-values.yaml
    # Use with: helm install app ./charts/app -f shared-alb-values.yaml
    
    ingress:
      enabled: true
      className: alb
      domain: ${local.cluster_fqdn}
      
      alb:
        enabled: true
        groupName: ${local.cluster_alb_group_name}
        # groupOrder: "10"  # Set unique order per app (10, 20, 30, etc.)
        scheme: ${local.cluster_alb_scheme}
        targetType: ip
        certificateArn: ${local.cluster_certificate_arn}
        
        healthcheck:
          path: /
          protocol: HTTP
          intervalSeconds: 15
          timeoutSeconds: 5
          successCodes: "200"
      
      externalDns:
        enabled: ${var.install_external_dns}
        # hostname: "myapp.${local.cluster_fqdn}"  # Set per app
        ttl: "60"
  EOT
}

# ============================================================================
# Kubernetes Ingress Template Output
# ============================================================================

output "kubernetes_ingress_template" {
  description = "Template for creating Kubernetes ingresses using shared ALB"
  value       = <<-EOT
    # Kubernetes Ingress Template for Shared ALB
    # Replace <APP_NAME> with your application name
    
    apiVersion: networking.k8s.io/v1
    kind: Ingress
    metadata:
      name: <APP_NAME>
      namespace: <NAMESPACE>
      annotations:
        # Shared ALB Configuration
        alb.ingress.kubernetes.io/group.name: ${local.cluster_alb_group_name}
        alb.ingress.kubernetes.io/group.order: "<ORDER>"  # 10, 20, 30, etc.
        alb.ingress.kubernetes.io/scheme: ${local.cluster_alb_scheme}
        alb.ingress.kubernetes.io/target-type: ip
        alb.ingress.kubernetes.io/certificate-arn: ${local.cluster_certificate_arn}
        alb.ingress.kubernetes.io/listen-ports: '[{"HTTPS":443}, {"HTTP":80}]'
        alb.ingress.kubernetes.io/ssl-redirect: '443'
        
        # Health Check
        alb.ingress.kubernetes.io/healthcheck-path: /
        alb.ingress.kubernetes.io/healthcheck-protocol: HTTP
        alb.ingress.kubernetes.io/success-codes: '200'
        ${var.install_external_dns ? "\n        # External DNS\n        external-dns.alpha.kubernetes.io/hostname: <APP_NAME>.${local.cluster_fqdn}" : ""}
    spec:
      ingressClassName: alb
      rules:
      - host: <APP_NAME>.${local.cluster_fqdn}
        http:
          paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: <SERVICE_NAME>
                port:
                  number: 80
  EOT
}

# ============================================================================
# Application Deployment Guide Output
# ============================================================================

output "application_deployment_guide" {
  description = "Quick guide for deploying applications with shared ALB"
  value       = <<-EOT
    ╔═══════════════════════════════════════════════════════════════╗
    ║          Shared ALB Configuration for ${local.cluster_name}
    ╚═══════════════════════════════════════════════════════════════╝
    
    Cluster Domain: ${local.cluster_fqdn}
    Wildcard Domain: ${local.wildcard_domain}
    Certificate ARN: ${local.cluster_certificate_arn}
    
    Shared ALB Configuration:
    ─────────────────────────────────────────────────────────────────
    Group Name: ${local.cluster_alb_group_name}
    Scheme: ${local.cluster_alb_scheme}
    ${local.cluster_alb_name != "" ? "Load Balancer Name: ${local.cluster_alb_name}\n    " : ""}${local.cluster_alb_tags != "" ? "Tags: ${local.cluster_alb_tags}\n    " : ""}
    Route53 Zone: ${local.route53_zone_name} (${local.route53_zone_id})
    External DNS: ${var.install_external_dns ? "Enabled" : "Disabled"}
    
    Quick Start - Deploy Application:
    ─────────────────────────────────────────────────────────────────
    
    # Save shared configuration
    terraform output -raw helm_shared_alb_values > shared-alb-values.yaml
    
    # Deploy application with Helm
    helm install myapp ./charts/myapp \\
      -f shared-alb-values.yaml \\
      --set ingress.alb.groupOrder=10 \\
      --set ingress.externalDns.hostname=myapp.${local.cluster_fqdn} \\
      --namespace myapp \\
      --create-namespace
    
    Application URLs:
    ─────────────────────────────────────────────────────────────────
    ArgoCD:  https://argocd.${local.cluster_fqdn}
    Your app will be: https://<app-name>.${local.cluster_fqdn}
    
    Examples:
    - https://vote.${local.cluster_fqdn}
    - https://result.${local.cluster_fqdn}
    - https://api.${local.cluster_fqdn}
    
    Template Files Created:
    ─────────────────────────────────────────────────────────────────
    Helm values: helm-shared-alb-values-${local.cluster_name}.yaml
    Kubernetes ingress: ingress-template-${local.cluster_name}.yaml
    Configuration: cluster-domain-config-${local.cluster_name}.txt
    
    Verification:
    ─────────────────────────────────────────────────────────────────
    # Check shared ALB
    kubectl get ingress -A -o custom-columns=NAME:.metadata.name,GROUP:.metadata.annotations.alb\\.ingress\\.kubernetes\\.io/group\\.name
    
    # Verify certificate
    echo | openssl s_client -connect argocd.${local.cluster_fqdn}:443 2>/dev/null | openssl x509 -noout -subject
    
    # Check DNS
    dig argocd.${local.cluster_fqdn} +short
    
    ╚═══════════════════════════════════════════════════════════════╝
  EOT
}

# ============================================================================
# DNS Record Examples
# ============================================================================

output "dns_record_examples" {
  description = "Example DNS records that External DNS will create"
  value = var.install_external_dns ? {
    argocd = {
      name   = "argocd.${local.cluster_fqdn}"
      type   = "A (ALIAS)"
      target = "Shared ALB hostname"
    }
    application_example = {
      name   = "myapp.${local.cluster_fqdn}"
      type   = "A (ALIAS)"
      target = "Shared ALB hostname (same as ArgoCD)"
    }
    ownership_tracking = {
      name   = "external-dns-argocd.${local.cluster_fqdn}"
      type   = "TXT"
      value  = "heritage=external-dns,owner=${var.external_dns_txt_owner_id != "" ? var.external_dns_txt_owner_id : local.cluster_name}"
    }
  } : null
}

# ============================================================================
# Quick Reference Outputs
# ============================================================================

output "ingress_configuration_reference" {
  description = "Quick reference for ingress configuration values"
  value = {
    # Use these values in your Helm charts or Kubernetes manifests
    domain          = local.cluster_fqdn
    wildcard        = local.wildcard_domain
    certificate_arn = local.cluster_certificate_arn
    alb_group       = local.cluster_alb_group_name
    alb_scheme      = local.cluster_alb_scheme
    route53_zone_id = local.route53_zone_id
    
    # Suggested group orders for different app types
    suggested_group_orders = {
      argocd      = "5"   # System tools (highest priority)
      frontend    = "10"  # User-facing applications
      api         = "20"  # API services
      admin       = "30"  # Admin interfaces
      monitoring  = "40"  # Monitoring tools
      docs        = "50"  # Documentation
      catch_all   = "100" # Default/catch-all routes
    }
  }
}

# ============================================================================
# Template File Paths
# ============================================================================

output "ingress_template_file" {
  description = "Path to Kubernetes ingress template file"
  value       = var.create_ingress_templates ? local_file.ingress_template[0].filename : ""
}

output "helm_values_template_file" {
  description = "Path to Helm shared values template file"
  value       = var.create_ingress_templates ? local_file.helm_shared_values[0].filename : ""
}

output "cluster_config_file" {
  description = "Path to cluster domain configuration file"
  value       = var.create_ingress_templates ? local_file.cluster_domain_config[0].filename : ""
}

# ============================================================================
# Verification Commands
# ============================================================================

output "verify_cluster_domain" {
  description = "Commands to verify cluster domain and certificate configuration"
  value       = <<-EOT
    # Verify Route53 zone
    aws route53 get-hosted-zone --id ${local.route53_zone_id}
    
    # List all records in zone
    aws route53 list-resource-record-sets --hosted-zone-id ${local.route53_zone_id} --output table
    
    ${var.create_cluster_certificate ? "# Verify certificate status\n    aws acm describe-certificate --certificate-arn ${local.cluster_certificate_arn}\n    \n    # Check certificate domains\n    aws acm describe-certificate --certificate-arn ${local.cluster_certificate_arn} --query 'Certificate.{Domain:DomainName,SANs:SubjectAlternativeNames,Status:Status}'\n    " : ""}
    # Test wildcard certificate
    echo | openssl s_client -connect argocd.${local.cluster_fqdn}:443 -servername argocd.${local.cluster_fqdn} 2>/dev/null | openssl x509 -noout -text | grep -A2 "Subject Alternative Name"
    
    # Verify DNS resolution
    nslookup argocd.${local.cluster_fqdn}
    dig argocd.${local.cluster_fqdn} +short
    
    # Check External DNS is managing the domain
    ${var.install_external_dns ? "kubectl logs -n external-dns -l app.kubernetes.io/name=external-dns --tail=50 | grep ${local.cluster_fqdn}" : "echo 'External DNS not enabled'"}
  EOT
}

# ============================================================================
# Example Application Configurations
# ============================================================================

output "example_helm_deployments" {
  description = "Example Helm deployment commands for common applications"
  value       = <<-EOT
    # Example 1: Deploy vote application
    # ─────────────────────────────────────────────────────────────
    helm install vote ./charts/vote \\
      -f helm-shared-alb-values-${local.cluster_name}.yaml \\
      --set image.repository=YOUR_ECR/vote \\
      --set image.tag=latest \\
      --set ingress.alb.groupOrder=10 \\
      --set ingress.externalDns.hostname=vote.${local.cluster_fqdn} \\
      --namespace voting-app \\
      --create-namespace
    
    # Example 2: Deploy result application
    # ─────────────────────────────────────────────────────────────
    helm install result ./charts/result \\
      -f helm-shared-alb-values-${local.cluster_name}.yaml \\
      --set image.repository=YOUR_ECR/result \\
      --set image.tag=latest \\
      --set ingress.alb.groupOrder=20 \\
      --set ingress.externalDns.hostname=result.${local.cluster_fqdn} \\
      --namespace voting-app
    
    # Example 3: Deploy API application
    # ─────────────────────────────────────────────────────────────
    helm install api ./charts/api \\
      -f helm-shared-alb-values-${local.cluster_name}.yaml \\
      --set ingress.alb.groupOrder=30 \\
      --set ingress.externalDns.hostname=api.${local.cluster_fqdn} \\
      --namespace api
    
    # Example 4: Deploy admin interface
    # ─────────────────────────────────────────────────────────────
    helm install admin ./charts/admin \\
      -f helm-shared-alb-values-${local.cluster_name}.yaml \\
      --set ingress.alb.groupOrder=40 \\
      --set ingress.externalDns.hostname=admin.${local.cluster_fqdn} \\
      --namespace admin
    
    # All applications will:
    # ✓ Share the same ALB (${local.cluster_alb_group_name})
    # ✓ Use the same certificate (${local.wildcard_domain})
    # ✓ Get automatic DNS records via External DNS
    # ✓ Be accessible via HTTPS
  EOT
}

# ============================================================================
# ArgoCD Application Template
# ============================================================================

output "argocd_application_template" {
  description = "ArgoCD Application manifest template for GitOps deployment"
  value       = <<-EOT
    # ArgoCD Application Template
    # Replace <APP_NAME> with your application name
    
    apiVersion: argoproj.io/v1alpha1
    kind: Application
    metadata:
      name: <APP_NAME>
      namespace: argocd
    spec:
      project: default
      source:
        repoURL: https://github.com/your-org/your-repo
        targetRevision: main
        path: charts/<APP_NAME>
        helm:
          values: |
            image:
              repository: YOUR_ECR/<APP_NAME>
              tag: latest
            
            ingress:
              enabled: true
              className: alb
              domain: ${local.cluster_fqdn}
              
              alb:
                enabled: true
                groupName: ${local.cluster_alb_group_name}
                groupOrder: "<ORDER>"  # Set unique order: 10, 20, 30, etc.
                scheme: ${local.cluster_alb_scheme}
                targetType: ip
                certificateArn: ${local.cluster_certificate_arn}
                
                healthcheck:
                  path: /
                  protocol: HTTP
                  intervalSeconds: 15
                  timeoutSeconds: 5
                  successCodes: "200"
              
              externalDns:
                enabled: ${var.install_external_dns}
                hostname: <APP_NAME>.${local.cluster_fqdn}
                ttl: "60"
      
      destination:
        server: https://kubernetes.default.svc
        namespace: <NAMESPACE>
      
      syncPolicy:
        automated:
          prune: true
          selfHeal: true
        syncOptions:
          - CreateNamespace=true
  EOT
}

# ============================================================================
# Domain Configuration Summary
# ============================================================================

output "domain_configuration_summary" {
  description = "Complete summary of domain and certificate configuration"
  value = {
    cluster_domain = {
      fqdn                = local.cluster_fqdn
      wildcard            = local.wildcard_domain
      zone_id             = local.route53_zone_id
      zone_name           = local.route53_zone_name
      zone_created        = var.create_cluster_domain
      name_servers        = var.create_cluster_domain ? aws_route53_zone.cluster_domain[0].name_servers : []
    }
    certificate = {
      arn                 = local.cluster_certificate_arn
      status              = var.create_cluster_certificate ? aws_acm_certificate.cluster_wildcard[0].status : "existing"
      created_by_terraform = var.create_cluster_certificate
      domains_covered     = var.create_cluster_certificate ? local.cert_san_domains : []
    }
    shared_alb = {
      group_name          = local.cluster_alb_group_name
      scheme              = local.cluster_alb_scheme
      load_balancer_name  = local.cluster_alb_name
      tags                = local.cluster_alb_tags
    }
    external_dns = {
      enabled             = var.install_external_dns
      manages_records     = var.install_external_dns
    }
  }
}