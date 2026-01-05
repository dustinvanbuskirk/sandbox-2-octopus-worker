================================================================================
Cluster Domain and Certificate Configuration
================================================================================

Cluster Name: ${cluster_name}
AWS Region: ${aws_region}
AWS Account: ${aws_account_id}

================================================================================
Domain Configuration
================================================================================

Cluster Domain (FQDN): ${cluster_fqdn}
Wildcard Domain: ${wildcard_domain}

Route53 Hosted Zone:
  Zone ID: ${zone_id}
  Zone Name: ${zone_name}

DNS Management: ${external_dns ? "External DNS (automatic)" : "Manual"}

================================================================================
ACM Certificate
================================================================================

Certificate ARN: ${certificate_arn}

Domains Covered:
  - ${wildcard_domain}  (wildcard - covers all subdomains)
  - ${cluster_fqdn}     (root domain)

Example subdomains automatically covered:
  - argocd.${cluster_fqdn}
  - vote.${cluster_fqdn}
  - result.${cluster_fqdn}
  - api.${cluster_fqdn}
  - admin.${cluster_fqdn}
  - docs.${cluster_fqdn}
  - Any other subdomain you create!

Validation Method: DNS (automatic via Route53)

================================================================================
Shared ALB Configuration
================================================================================

ALB Group Name: ${alb_group_name}
  ⚠️  CRITICAL: All ingresses MUST use this exact group name to share the ALB

ALB Scheme: ${alb_scheme}

%{ if alb_name != "" ~}
Load Balancer Name: ${alb_name}
%{ else ~}
Load Balancer Name: Auto-generated (k8s-{group}-{hash})
%{ endif ~}

%{ if alb_tags != "" ~}
ALB Tags: ${alb_tags}
%{ endif ~}

Target Type: IP (for EKS Auto Mode)

SSL/TLS:
  - Certificate: ${wildcard_domain}
  - Listeners: HTTPS (443), HTTP (80)
  - Redirect: HTTP → HTTPS

================================================================================
Application Deployment - Quick Start
================================================================================

1. Save Helm shared values:
   terraform output -raw helm_shared_alb_values > shared-alb-values.yaml

2. Deploy application:
   helm install myapp ./charts/myapp \
     -f shared-alb-values.yaml \
     --set ingress.alb.groupOrder=10 \
     --set ingress.externalDns.hostname=myapp.${cluster_fqdn} \
     --namespace myapp \
     --create-namespace

3. Verify:
   curl -I https://myapp.${cluster_fqdn}

================================================================================
Ingress Priority Guidelines
================================================================================

Recommended group.order values:

  5:   ArgoCD (system tools - highest priority)
  10:  Frontend applications (user-facing)
  20:  Backend APIs
  30:  Admin interfaces
  40:  Monitoring tools (Prometheus, Grafana)
  50:  Documentation sites
  60:  Development tools
  100: Catch-all / default backends (lowest priority)

Use increments of 10 to allow inserting apps between existing priorities.

================================================================================
URLs for Common Applications
================================================================================

System Tools:
  ArgoCD:     https://argocd.${cluster_fqdn}
  Gateway:    https://gateway.${cluster_fqdn}
  
Applications:
  Vote:       https://vote.${cluster_fqdn}
  Result:     https://result.${cluster_fqdn}
  Worker:     (no ingress - internal only)
  
APIs:
  REST API:   https://api.${cluster_fqdn}
  GraphQL:    https://graphql.${cluster_fqdn}
  
Admin:
  Admin UI:   https://admin.${cluster_fqdn}
  Dashboard:  https://dashboard.${cluster_fqdn}

All use:
  - Same ALB (${alb_group_name})
  - Same wildcard certificate
%{ if external_dns ~}
  - Automatic DNS records (External DNS)
%{ else ~}
  - Manual DNS records (create in Route53)
%{ endif ~}

================================================================================
Verification Commands
================================================================================

# 1. Verify Route53 zone
aws route53 get-hosted-zone --id ${zone_id}

# 2. List DNS records in zone
aws route53 list-resource-record-sets --hosted-zone-id ${zone_id} --output table

# 3. Check certificate status
aws acm describe-certificate --certificate-arn ${certificate_arn} --region ${aws_region}

# 4. Verify certificate domains
aws acm describe-certificate --certificate-arn ${certificate_arn} \
  --query 'Certificate.{Domain:DomainName,SANs:SubjectAlternativeNames,Status:Status}'

# 5. List all ingresses in cluster
kubectl get ingress -A

# 6. Verify all use shared ALB group
kubectl get ingress -A -o custom-columns=NAME:.metadata.name,NAMESPACE:.metadata.namespace,GROUP:.metadata.annotations.alb\\.ingress\\.kubernetes\\.io/group\\.name,ORDER:.metadata.annotations.alb\\.ingress\\.kubernetes\\.io/group\\.order

# 7. Check ALB creation (should see only ONE)
aws elbv2 describe-load-balancers \
  --query 'LoadBalancers[?contains(LoadBalancerName, `${alb_group_name}`)].{Name:LoadBalancerName,DNS:DNSName,State:State.Code}' \
  --output table

%{ if external_dns ~}
# 8. Check External DNS logs
kubectl logs -n external-dns -l app.kubernetes.io/name=external-dns --tail=50

# 9. Verify External DNS created records
aws route53 list-resource-record-sets --hosted-zone-id ${zone_id} \
  --query "ResourceRecordSets[?Type=='A' || Type=='TXT']" \
  --output table
%{ endif ~}

# 10. Test DNS resolution
nslookup argocd.${cluster_fqdn}
%{ if external_dns ~}
nslookup vote.${cluster_fqdn}
nslookup result.${cluster_fqdn}
%{ endif ~}

# 11. Test HTTPS endpoints
curl -I https://argocd.${cluster_fqdn}
%{ if external_dns ~}
curl -I https://vote.${cluster_fqdn}
curl -I https://result.${cluster_fqdn}
%{ endif ~}

# 12. Verify certificate matches
echo | openssl s_client -connect argocd.${cluster_fqdn}:443 -servername argocd.${cluster_fqdn} 2>/dev/null | openssl x509 -noout -subject -ext subjectAltName

================================================================================
Cost Summary
================================================================================

Monthly Costs (estimated):
  - Route53 Hosted Zone: $0.50
  - Route53 Queries: ~$0.40 per million queries
  - ACM Certificate: FREE
  - Shared ALB: ~$16.00
  - ALB Data Transfer: Variable (depends on traffic)

With shared ALB (5 applications):
  Total: ~$17/month

Without shared ALB (5 applications):
  Total: ~$81/month (5 ALBs × $16 + Route53)

SAVINGS: ~$64/month (79%)

================================================================================
Security Notes
================================================================================

Certificate:
  ✓ Wildcard certificate (${wildcard_domain})
  ✓ Covers all subdomains automatically
  ✓ Validated via DNS (automatic)
  ✓ Auto-renewed by ACM
  ✓ TLS 1.2+ only

ALB:
  ✓ HTTPS enforced (HTTP redirects to HTTPS)
  ✓ Security groups managed by ALB Controller
  ✓ Health checks for all target groups
  ✓ Multi-AZ for high availability

DNS:
%{ if external_dns ~}
  ✓ Managed by External DNS (IRSA authentication)
  ✓ TXT records track ownership
  ✓ Automatic updates
  ✓ No long-lived credentials
%{ else ~}
  ⚠ Manual DNS management required
  - Create A (ALIAS) records in Route53
  - Point to ALB hostname
%{ endif ~}

================================================================================
Template Files Available
================================================================================

1. Kubernetes Ingress Template:
   File: ingress-template-${cluster_name}.yaml
   Use for: Creating raw Kubernetes ingress manifests

2. Helm Shared Values:
   File: This file (helm-shared-alb-values-${cluster_name}.yaml)
   Use for: Deploying Helm charts with shared ALB

3. Cluster Configuration:
   File: cluster-domain-config-${cluster_name}.txt
   Use for: Reference and documentation

================================================================================
Next Steps
================================================================================

1. Verify certificate is issued:
   aws acm describe-certificate --certificate-arn ${certificate_arn}
   Status should be: ISSUED

2. Deploy your first application:
   helm install vote ./charts/vote \
     -f helm-shared-alb-values-${cluster_name}.yaml \
     --set ingress.alb.groupOrder=10 \
     --set ingress.externalDns.hostname=vote.${cluster_fqdn}

3. Check shared ALB was created:
   kubectl get ingress -A
   aws elbv2 describe-load-balancers

%{ if external_dns ~}
4. Verify External DNS created records:
   kubectl logs -n external-dns -l app.kubernetes.io/name=external-dns
   nslookup vote.${cluster_fqdn}
%{ else ~}
4. Create DNS record manually:
   - Get ALB hostname from: kubectl get ingress
   - Create A (ALIAS) record in Route53
   - Point vote.${cluster_fqdn} to ALB hostname
%{ endif ~}

5. Test HTTPS:
   curl -I https://vote.${cluster_fqdn}

6. Add more applications:
   - Use same shared-alb-values.yaml
   - Set unique groupOrder (20, 30, 40, etc.)
   - Set unique hostname
   - All share the SAME ALB!

================================================================================
Support
================================================================================

For issues with:
  - Domain/Certificate: Check ACM certificate status and DNS validation
  - Shared ALB: Check ALB Controller logs
  - External DNS: Check External DNS logs
  - Ingress: Check ingress events and ALB target groups

Terraform Outputs:
  terraform output cluster_domain
  terraform output cluster_certificate_arn
  terraform output shared_alb_group_name
  terraform output application_deployment_guide

Documentation:
  - README-ARGOCD-SHARED-ALB.md
  - ALB-GROUPING-GUIDE.md
  - README-EXTERNAL-DNS.md

================================================================================