# ArgoCD Ingress Outputs
# Output values for ArgoCD ALB Ingress configuration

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

output "argocd_alb_hostname" {
  description = "ALB hostname for ArgoCD ingress"
  value       = var.install_argocd && var.argocd_create_ingress ? try(data.kubernetes_ingress_v1.argocd[0].status[0].load_balancer[0].ingress[0].hostname, "") : ""
}

# ============================================================================
# Certificate Outputs
# ============================================================================

output "argocd_certificate_arn" {
  description = "ARN of the ACM certificate for ArgoCD"
  value       = var.install_argocd && var.argocd_create_ingress ? local.argocd_certificate_arn : ""
}

output "argocd_certificate_status" {
  description = "Status of the ACM certificate"
  value       = var.install_argocd && var.argocd_create_ingress && var.argocd_create_certificate ? aws_acm_certificate.argocd[0].status : ""
}

output "argocd_certificate_domain_validation_options" {
  description = "Domain validation options for the certificate"
  value       = var.install_argocd && var.argocd_create_ingress && var.argocd_create_certificate ? aws_acm_certificate.argocd[0].domain_validation_options : []
  sensitive   = true
}

# ============================================================================
# Route53 Outputs
# ============================================================================

output "argocd_route53_zone_id" {
  description = "Route53 hosted zone ID for ArgoCD domain"
  value       = var.install_argocd && var.argocd_create_ingress ? data.aws_route53_zone.argocd[0].zone_id : ""
}

output "argocd_route53_zone_name" {
  description = "Route53 hosted zone name"
  value       = var.install_argocd && var.argocd_create_ingress ? data.aws_route53_zone.argocd[0].name : ""
}

output "argocd_route53_record_name" {
  description = "Route53 record name for ArgoCD"
  value       = var.install_argocd && var.argocd_create_ingress && var.argocd_create_route53_record ? aws_route53_record.argocd[0].name : ""
}

output "argocd_route53_record_fqdn" {
  description = "Full FQDN of the Route53 record"
  value       = var.install_argocd && var.argocd_create_ingress && var.argocd_create_route53_record ? aws_route53_record.argocd[0].fqdn : ""
}

# ============================================================================
# AWS Load Balancer Controller Outputs
# ============================================================================

output "alb_controller_installed" {
  description = "Whether AWS Load Balancer Controller was installed"
  value       = var.install_argocd && var.argocd_create_ingress && var.argocd_install_alb_controller
}

output "alb_controller_role_arn" {
  description = "ARN of IAM role for AWS Load Balancer Controller"
  value       = var.install_argocd && var.argocd_create_ingress && var.argocd_install_alb_controller && var.argocd_create_alb_controller_role ? aws_iam_role.aws_load_balancer_controller[0].arn : ""
}

output "alb_controller_role_name" {
  description = "Name of IAM role for AWS Load Balancer Controller"
  value       = var.install_argocd && var.argocd_create_ingress && var.argocd_install_alb_controller && var.argocd_create_alb_controller_role ? aws_iam_role.aws_load_balancer_controller[0].name : ""
}

output "alb_controller_policy_arn" {
  description = "ARN of IAM policy attached to AWS Load Balancer Controller"
  value       = var.install_argocd && var.argocd_create_ingress && var.argocd_install_alb_controller && var.argocd_create_alb_controller_role ? local.alb_controller_policy_arn : ""
}

# ============================================================================
# Gateway Integration Outputs
# ============================================================================

output "argocd_url_for_gateway" {
  description = "ArgoCD URL that should be used by Octopus ArgoCD Gateway (uses ingress URL if available)"
  value       = var.install_argocd ? local.argocd_url_for_gateway : ""
}

output "gateway_using_ingress_url" {
  description = "Whether the Gateway is configured to use the ArgoCD ingress URL"
  value       = var.install_argocd && var.argocd_create_ingress
}

# ============================================================================
# Diagnostics - IAM Permissions
# ============================================================================

output "alb_controller_iam_diagnostics" {
  description = "Commands to diagnose ALB controller IAM permissions issues"
  value       = var.install_argocd && var.argocd_create_ingress && var.argocd_install_alb_controller ? (<<-EOT
    # Check ALB Controller IAM Role
    aws iam get-role --role-name ${var.argocd_create_alb_controller_role ? aws_iam_role.aws_load_balancer_controller[0].name : "ROLE_NOT_CREATED"}
    
    # List attached policies
    aws iam list-attached-role-policies --role-name ${var.argocd_create_alb_controller_role ? aws_iam_role.aws_load_balancer_controller[0].name : "ROLE_NOT_CREATED"}
    
    # Get policy document
    aws iam get-policy --policy-arn ${var.argocd_create_alb_controller_role ? local.alb_controller_policy_arn : "POLICY_NOT_CREATED"}
    
    # Get policy version details
    aws iam get-policy-version --policy-arn ${var.argocd_create_alb_controller_role ? local.alb_controller_policy_arn : "POLICY_NOT_CREATED"} --version-id v1
    
    # Check service account annotation
    kubectl get sa aws-load-balancer-controller -n kube-system -o yaml
    
    # Check ALB controller logs for errors
    kubectl logs -n kube-system deployment/aws-load-balancer-controller --tail=100
    
    # Verify the role trust relationship
    aws iam get-role --role-name ${var.argocd_create_alb_controller_role ? aws_iam_role.aws_load_balancer_controller[0].name : "ROLE_NOT_CREATED"} --query 'Role.AssumeRolePolicyDocument'
  EOT
  ) : ""
}

# ============================================================================
# Verification Commands
# ============================================================================

output "verify_argocd_ingress" {
  description = "Commands to verify ArgoCD ingress configuration"
  value       = var.install_argocd && var.argocd_create_ingress ? (<<-EOT
    # Check ingress status
    kubectl get ingress argocd-server -n ${var.argocd_namespace}
    
    # Get ALB details
    kubectl describe ingress argocd-server -n ${var.argocd_namespace}
    
    # Check AWS Load Balancer Controller logs
    kubectl logs -n kube-system deployment/aws-load-balancer-controller --tail=50
    
    # Test DNS resolution
    nslookup ${local.argocd_fqdn}
    
    # Test HTTPS endpoint
    curl -I https://${local.argocd_fqdn}
    
    # Access ArgoCD UI
    open https://${local.argocd_fqdn}
    
    # Verify certificate
    echo | openssl s_client -connect ${local.argocd_fqdn}:443 -servername ${local.argocd_fqdn} 2>/dev/null | openssl x509 -noout -subject
  EOT 
  ) : ""
}

output "verify_alb_controller" {
  description = "Commands to verify AWS Load Balancer Controller"
  value       = var.install_argocd && var.argocd_create_ingress && var.argocd_install_alb_controller ? (<<-EOT
    # Check controller pods
    kubectl get pods -n kube-system -l app.kubernetes.io/name=aws-load-balancer-controller
    
    # Check controller logs
    kubectl logs -n kube-system deployment/aws-load-balancer-controller --tail=100
    
    # Verify service account
    kubectl get sa aws-load-balancer-controller -n kube-system -o yaml
    
    # Check IRSA annotation
    kubectl get sa aws-load-balancer-controller -n kube-system -o jsonpath='{.metadata.annotations.eks\.amazonaws\.com/role-arn}'
  EOT 
  ) : ""
}

output "verify_certificate" {
  description = "Commands to verify ACM certificate"
  value       = var.install_argocd && var.argocd_create_ingress && var.argocd_create_certificate ? (<<-EOT
    # Check certificate status
    aws acm describe-certificate --certificate-arn ${aws_acm_certificate.argocd[0].arn} --region ${var.aws_region}
    
    # List certificate validation records
    aws acm describe-certificate --certificate-arn ${aws_acm_certificate.argocd[0].arn} --region ${var.aws_region} --query 'Certificate.DomainValidationOptions'
    
    # Verify DNS validation records in Route53
    aws route53 list-resource-record-sets --hosted-zone-id ${data.aws_route53_zone.argocd[0].zone_id} --query "ResourceRecordSets[?Name=='${local.argocd_fqdn}.']"
  EOT 
  ) : ""
}

# ============================================================================
# Ingress Configuration Summary
# ============================================================================

output "argocd_ingress_configuration" {
  description = "Summary of ArgoCD ingress configuration"
  value = var.install_argocd && var.argocd_create_ingress ? {
    enabled             = true
    fqdn                = local.argocd_fqdn
    url                 = "https://${local.argocd_fqdn}"
    scheme              = var.argocd_ingress_scheme
    protocol_version    = var.argocd_alb_protocol_version
    certificate_arn     = local.argocd_certificate_arn
    certificate_created = var.argocd_create_certificate
    route53_zone        = var.argocd_route53_zone_name
    route53_record      = var.argocd_create_route53_record
    alb_controller      = var.argocd_install_alb_controller
    gateway_url         = local.argocd_url_for_gateway
  } : null
}

# ============================================================================
# Troubleshooting Outputs
# ============================================================================

output "argocd_ingress_troubleshooting" {
  description = "Troubleshooting steps for ArgoCD ingress issues"
  value       = var.install_argocd && var.argocd_create_ingress ? (<<-EOT
    Common Issues and Solutions:
    ==========================================
    
    1. IAM Permissions Error (UnauthorizedOperation):
       - Verify IAM role has the correct policy attached:
         aws iam list-attached-role-policies --role-name ${var.argocd_create_alb_controller_role ? aws_iam_role.aws_load_balancer_controller[0].name : "ROLE_NOT_CREATED"}
       
       - Check the policy contains ec2:DescribeSecurityGroups:
         aws iam get-policy-version --policy-arn ${var.argocd_create_alb_controller_role ? local.alb_controller_policy_arn : "POLICY_NOT_CREATED"} --version-id v1 | jq '.PolicyVersion.Document'
       
       - Verify service account has correct annotation:
         kubectl get sa aws-load-balancer-controller -n kube-system -o jsonpath='{.metadata.annotations.eks\.amazonaws\.com/role-arn}'
       
       - Check ALB controller logs for specific permission errors:
         kubectl logs -n kube-system deployment/aws-load-balancer-controller | grep -i "unauthorized\|forbidden"
       
       - If policy exists but permissions denied, wait 30 seconds for IAM propagation
       - Check for AWS Organizations SCPs or permission boundaries that might block
    
    2. ALB not provisioned:
       - Check AWS Load Balancer Controller logs:
         kubectl logs -n kube-system deployment/aws-load-balancer-controller
       - Verify subnet tags for auto-discovery:
         aws ec2 describe-subnets --subnet-ids ${join(" ", var.subnet_ids)}
       - Subnets need tags: kubernetes.io/role/elb=1 (public) or kubernetes.io/role/internal-elb=1 (private)
    
    3. Certificate not validating:
       - Check DNS validation records are created:
         aws route53 list-resource-record-sets --hosted-zone-id ${data.aws_route53_zone.argocd[0].zone_id}
       - Verify certificate status:
         aws acm describe-certificate --certificate-arn ${local.argocd_certificate_arn}
       - DNS propagation can take 5-10 minutes
    
    4. 502 Bad Gateway:
       - ArgoCD pods must be running:
         kubectl get pods -n ${var.argocd_namespace}
       - Check target group health:
         kubectl get targetgroupbindings -n ${var.argocd_namespace}
       - Verify security groups allow traffic from ALB to pods
    
    5. Domain not resolving:
       - Check Route53 record:
         nslookup ${local.argocd_fqdn}
       - Verify A record points to ALB:
         dig ${local.argocd_fqdn}
       - DNS propagation can take up to 5 minutes
    
    6. SSL/TLS errors:
       - Verify certificate is attached to ALB:
         kubectl describe ingress argocd-server -n ${var.argocd_namespace}
       - Check certificate ARN matches:
         echo ${local.argocd_certificate_arn}
       - Ensure certificate is in the same region as ALB
    
    7. Ingress stuck on destroy:
       - Check ALB controller can delete resources (IAM permissions)
       - Manually remove finalizers if stuck:
         kubectl patch ingress argocd-server -n ${var.argocd_namespace} -p '{"metadata":{"finalizers":null}}' --type=merge
       - Force delete:
         kubectl delete ingress argocd-server -n ${var.argocd_namespace} --grace-period=0 --force
    
    Get ALB ARN:
      kubectl get ingress argocd-server -n ${var.argocd_namespace} -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' | cut -d'-' -f1
    
    View ALB in AWS Console:
      https://console.aws.amazon.com/ec2/v2/home?region=${var.aws_region}#LoadBalancers:
  EOT 
  ) : ""
}