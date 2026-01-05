# ArgoCD ALB Ingress Configuration Guide

This guide covers setting up an AWS Application Load Balancer (ALB) Ingress for ArgoCD with automatic Route53 DNS and ACM SSL certificate management.

## Table of Contents
- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Quick Start](#quick-start)
- [Configuration Options](#configuration-options)
- [Architecture](#architecture)
- [Installation Scenarios](#installation-scenarios)
- [Subnet Tagging Requirements](#subnet-tagging-requirements)
- [Gateway Integration](#gateway-integration)
- [Verification](#verification)
- [Troubleshooting](#troubleshooting)

## Overview

The ALB Ingress configuration provides:
- **Automatic SSL/TLS**: ACM certificate with DNS validation
- **DNS Management**: Route53 A record creation
- **Load Balancing**: AWS ALB for high availability
- **Security**: HTTPS-only access with certificate validation
- **Integration**: Automatic URL configuration for Octopus ArgoCD Gateway

### What Gets Created

1. **ACM Certificate**: SSL/TLS certificate for your domain
2. **Route53 Records**: DNS validation records + A record pointing to ALB
3. **AWS Load Balancer Controller**: Kubernetes controller for ALB management
4. **ALB**: Application Load Balancer with HTTPS listener
5. **Kubernetes Ingress**: Ingress resource with ALB annotations

## Prerequisites

### Required

- **Route53 Hosted Zone**: Domain must be managed in Route53
- **VPC Subnets**: At least 2 subnets in different AZs
- **Subnet Tags**: Subnets must be tagged for auto-discovery (see below)
- **IAM Permissions**: Permissions to create ALB, ACM certificates, Route53 records

### Optional

- Existing ACM certificate (can skip certificate creation)
- Existing AWS Load Balancer Controller (can skip controller installation)

## Quick Start

### 1. Prepare Subnet Tags

**For internet-facing ALB:**
```bash
# Tag public subnets
aws ec2 create-tags \
  --resources subnet-xxxxx subnet-yyyyy \
  --tags Key=kubernetes.io/role/elb,Value=1
```

**For internal ALB:**
```bash
# Tag private subnets
aws ec2 create-tags \
  --resources subnet-xxxxx subnet-yyyyy \
  --tags Key=kubernetes.io/role/internal-elb,Value=1
```

### 2. Configure Terraform

Add to your `terraform.tfvars`:

```hcl
# Enable ArgoCD with ingress
install_argocd = true

# Ingress configuration
argocd_create_ingress        = true
argocd_route53_zone_name     = "example.com"
argocd_ingress_subdomain     = "argocd"  # Creates argocd.example.com
argocd_create_certificate    = true
argocd_install_alb_controller = true

# Optional: Gateway integration
install_octopus_argocd_gateway = true
```

### 3. Apply Configuration

```bash
terraform apply
```

### 4. Access ArgoCD

```bash
# Get URL from outputs
terraform output argocd_url

# Wait for certificate validation (5-10 minutes)
terraform output argocd_certificate_status

# Access ArgoCD
open https://argocd.example.com
```

## Configuration Options

### Basic Ingress Configuration

```hcl
# Enable ingress
argocd_create_ingress = true

# Domain configuration
argocd_route53_zone_name = "example.com"      # Your Route53 zone
argocd_ingress_subdomain = "argocd"           # Subdomain (optional)

# Creates: argocd.example.com
# Or leave subdomain empty to use root domain
```

### Certificate Options

**Option 1: Create New Certificate (Recommended)**
```hcl
argocd_create_certificate = true
argocd_certificate_san_domains = []  # Additional SANs if needed
```

**Option 2: Use Existing Certificate**
```hcl
argocd_create_certificate = false
argocd_existing_certificate_arn = "arn:aws:acm:us-east-1:123456789012:certificate/xxx"
```

**Option 3: Wildcard Certificate**
```hcl
argocd_create_certificate = true
argocd_ingress_subdomain = "argocd"
argocd_certificate_san_domains = ["*.example.com"]
```

### ALB Configuration

**Internet-Facing ALB (Default)**
```hcl
argocd_ingress_scheme = "internet-facing"
```

**Internal ALB (Private)**
```hcl
argocd_ingress_scheme = "internal"
```

**Custom ALB Annotations**
```hcl
argocd_ingress_annotations = {
  "alb.ingress.kubernetes.io/load-balancer-name" = "argocd-production"
  "alb.ingress.kubernetes.io/tags"               = "Environment=Production,Team=Platform"
  "alb.ingress.kubernetes.io/group.name"         = "argocd"
  "alb.ingress.kubernetes.io/shield-advanced-protection" = "true"
}
```

### AWS Load Balancer Controller

**Install Controller (Default)**
```hcl
argocd_install_alb_controller      = true
argocd_create_alb_controller_role  = true
argocd_create_alb_controller_policy = true
```

**Use Existing Controller**
```hcl
argocd_install_alb_controller = false
```

**Use Existing IAM Role**
```hcl
argocd_install_alb_controller          = true
argocd_create_alb_controller_role      = false
argocd_existing_alb_controller_role_arn = "arn:aws:iam::123456789012:role/AmazonEKSLoadBalancerControllerRole"
```

### Route53 Configuration

**Auto-Create DNS Record (Default)**
```hcl
argocd_create_route53_record = true
```

**Manual DNS Management**
```hcl
argocd_create_route53_record = false
# Then manually create A record pointing to ALB
```

### Regional Configuration

ALB Hosted Zone IDs vary by region:

```hcl
# us-east-1
argocd_alb_hosted_zone_id = "Z35SXDOTRQ7X7K"

# us-west-2
argocd_alb_hosted_zone_id = "Z1H1FL5HABSF5"

# eu-west-1
argocd_alb_hosted_zone_id = "Z32O12XQLNTSW2"

# See: https://docs.aws.amazon.com/general/latest/gr/elb.html
```

## Architecture

```
                                    ┌─────────────────────┐
                                    │   Route53 Zone      │
                                    │   example.com       │
                                    └──────────┬──────────┘
                                               │
                                               │ A Record
                                               ▼
┌─────────────┐                    ┌─────────────────────┐
│   Internet  │────HTTPS───────────▶│   Application LB    │
└─────────────┘   Port 443          │  (ALB with ACM)     │
                  SSL/TLS            └──────────┬──────────┘
                                               │
                                               │ Target Group
                                               ▼
                                    ┌─────────────────────┐
                                    │   ArgoCD Server     │
                                    │   Service (HTTPS)   │
                                    │   Port 443          │
                                    └──────────┬──────────┘
                                               │
                                               ▼
                                    ┌─────────────────────┐
                                    │   ArgoCD Pods       │
                                    │   (2+ replicas)     │
                                    └─────────────────────┘
```

## Installation Scenarios

### Scenario 1: Complete Setup

Everything managed by Terraform:

```hcl
install_argocd                  = true
argocd_create_ingress           = true
argocd_route53_zone_name        = "example.com"
argocd_ingress_subdomain        = "argocd"
argocd_create_certificate       = true
argocd_install_alb_controller   = true
argocd_create_route53_record    = true
```

**Timeline:**
- Cluster creation: 15-20 minutes
- Certificate validation: 5-10 minutes
- ALB provisioning: 2-3 minutes
- **Total**: ~25-35 minutes

### Scenario 2: Use Existing Certificate

Faster deployment with pre-existing certificate:

```hcl
install_argocd                     = true
argocd_create_ingress              = true
argocd_route53_zone_name           = "example.com"
argocd_create_certificate          = false
argocd_existing_certificate_arn    = "arn:aws:acm:us-east-1:123456789012:certificate/xxx"
argocd_install_alb_controller      = true
```

**Timeline:**
- Cluster creation: 15-20 minutes
- ALB provisioning: 2-3 minutes
- **Total**: ~17-23 minutes

### Scenario 3: Internal-Only ArgoCD

Private ALB for internal access:

```hcl
install_argocd               = true
argocd_create_ingress        = true
argocd_route53_zone_name     = "internal.example.com"
argocd_ingress_subdomain     = "argocd"
argocd_ingress_scheme        = "internal"
argocd_install_alb_controller = true

# Use private subnets with tag: kubernetes.io/role/internal-elb=1
```

### Scenario 4: ArgoCD + Gateway with Ingress

Complete setup with Gateway integration:

```hcl
# ArgoCD with ingress
install_argocd                  = true
argocd_create_ingress           = true
argocd_route53_zone_name        = "example.com"
argocd_ingress_subdomain        = "argocd"
argocd_create_certificate       = true
argocd_install_alb_controller   = true

# Gateway (automatically uses ingress URL)
install_octopus_argocd_gateway = true
gateway_service_type           = "LoadBalancer"

# Gateway will use: https://argocd.example.com
```

### Scenario 5: Multi-Environment

Separate ArgoCD instances per environment:

```hcl
# Development
argocd_ingress_subdomain = "argocd-dev"
# Creates: argocd-dev.example.com

# Staging
argocd_ingress_subdomain = "argocd-staging"
# Creates: argocd-staging.example.com

# Production
argocd_ingress_subdomain = "argocd"
# Creates: argocd.example.com
```

## Subnet Tagging Requirements

### Why Tags Are Needed

AWS Load Balancer Controller uses subnet tags to:
- Discover subnets for ALB placement
- Determine if ALB should be internet-facing or internal
- Ensure high availability across AZs

### Required Tags

**For Internet-Facing ALBs:**
```bash
kubernetes.io/role/elb = 1
```

**For Internal ALBs:**
```bash
kubernetes.io/role/internal-elb = 1
```

### How to Tag Subnets

**Using AWS CLI:**
```bash
# Tag public subnets for internet-facing ALB
aws ec2 create-tags \
  --resources subnet-12345678 subnet-87654321 \
  --tags Key=kubernetes.io/role/elb,Value=1

# Tag private subnets for internal ALB
aws ec2 create-tags \
  --resources subnet-abcdefgh subnet-hgfedcba \
  --tags Key=kubernetes.io/role/internal-elb,Value=1
```

**Using Terraform:**
```hcl
resource "aws_ec2_tag" "subnet_elb" {
  for_each    = toset(var.public_subnet_ids)
  resource_id = each.value
  key         = "kubernetes.io/role/elb"
  value       = "1"
}
```

**Using AWS Console:**
1. Go to VPC → Subnets
2. Select subnet
3. Click "Tags" tab
4. Add tag: `kubernetes.io/role/elb` = `1`

### Verify Tags

```bash
# Check subnet tags
aws ec2 describe-subnets \
  --subnet-ids subnet-xxxxx \
  --query 'Subnets[0].Tags'
```

## Gateway Integration

When both ArgoCD ingress and Gateway are enabled, the Gateway automatically uses the ingress URL.

### Automatic Configuration

```hcl
install_argocd                 = true
argocd_create_ingress          = true
argocd_route53_zone_name       = "example.com"
install_octopus_argocd_gateway = true
```

**Result:**
- Gateway connects to: `https://argocd.example.com`
- No manual URL configuration needed
- Uses ACM certificate for secure connection

### Verify Integration

```bash
# Check Gateway's ArgoCD URL
terraform output gateway_argocd_server_url

# Should show: https://argocd.example.com

# Verify in Gateway logs
kubectl logs -n octopus-argocd-gateway -l app.kubernetes.io/name=octopus-argocd-gateway
```

### Benefits

- ✅ Single HTTPS endpoint for both Gateway and UI
- ✅ Proper SSL/TLS validation
- ✅ No certificate warnings
- ✅ Production-ready configuration

## Verification

### 1. Check Certificate Status

```bash
# View certificate details
terraform output argocd_certificate_arn

# Check validation status
aws acm describe-certificate \
  --certificate-arn $(terraform output -raw argocd_certificate_arn) \
  --region us-east-1 \
  --query 'Certificate.Status'

# Should return: "ISSUED"
```

### 2. Verify DNS Resolution

```bash
# Check DNS resolution
nslookup argocd.example.com

# Should resolve to ALB hostname

# Detailed DNS query
dig argocd.example.com

# Check propagation
for ns in $(dig +short example.com NS); do
  echo "Checking $ns"
  dig @$ns argocd.example.com +short
done
```

### 3. Test HTTPS Endpoint

```bash
# Test HTTPS connection
curl -I https://argocd.example.com

# Expected: HTTP/2 200

# Verify certificate
openssl s_client -connect argocd.example.com:443 -servername argocd.example.com < /dev/null 2>/dev/null | openssl x509 -noout -text | grep -A2 "Subject:"
```

### 4. Check Ingress Status

```bash
# View ingress
kubectl get ingress argocd-server -n argocd

# Detailed ingress info
kubectl describe ingress argocd-server -n argocd

# Check ALB hostname
kubectl get ingress argocd-server -n argocd -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'
```

### 5. Verify ALB Controller

```bash
# Check controller pods
kubectl get pods -n kube-system -l app.kubernetes.io/name=aws-load-balancer-controller

# View controller logs
kubectl logs -n kube-system deployment/aws-load-balancer-controller --tail=50
```

### 6. Test ArgoCD Access

```bash
# Access ArgoCD UI
open https://argocd.example.com

# Login with CLI
ARGOCD_PASSWORD=$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d)
argocd login argocd.example.com --username admin --password $ARGOCD_PASSWORD
```

## Troubleshooting

### Issue: Certificate Validation Pending

**Symptoms:**
- Certificate status shows "PENDING_VALIDATION"
- DNS validation records not working

**Solutions:**

1. **Check DNS validation records:**
   ```bash
   aws acm describe-certificate \
     --certificate-arn $(terraform output -raw argocd_certificate_arn) \
     --query 'Certificate.DomainValidationOptions'
   ```

2. **Verify Route53 records:**
   ```bash
   aws route53 list-resource-record-sets \
     --hosted-zone-id $(terraform output -raw argocd_route53_zone_id) \
     --query "ResourceRecordSets[?Type=='CNAME']"
   ```

3. **Wait for propagation:**
   - DNS propagation: 5-10 minutes
   - ACM validation: 5-30 minutes after DNS propagation

4. **Re-apply if needed:**
   ```bash
   terraform apply -replace="aws_route53_record.argocd_cert_validation[0]"
   ```

### Issue: ALB Not Created

**Symptoms:**
- Ingress shows no LoadBalancer address
- No ALB in AWS Console

**Solutions:**

1. **Check subnet tags:**
   ```bash
   # Verify tags exist
   aws ec2 describe-subnets --subnet-ids subnet-xxxxx \
     --query 'Subnets[0].Tags[?Key==`kubernetes.io/role/elb`]'
   ```

2. **Check ALB controller logs:**
   ```bash
   kubectl logs -n kube-system deployment/aws-load-balancer-controller --tail=100
   ```

3. **Verify IRSA:**
   ```bash
   kubectl get sa aws-load-balancer-controller -n kube-system -o jsonpath='{.metadata.annotations.eks\.amazonaws\.com/role-arn}'
   ```

4. **Check IAM role trust policy:**
   ```bash
   aws iam get-role --role-name $(terraform output -raw alb_controller_role_name) \
     --query 'Role.AssumeRolePolicyDocument'
   ```

### Issue: 502 Bad Gateway

**Symptoms:**
- ALB responds with 502 error
- ArgoCD UI not accessible

**Solutions:**

1. **Check ArgoCD pods:**
   ```bash
   kubectl get pods -n argocd
   kubectl logs -n argocd deployment/argocd-server
   ```

2. **Verify target group health:**
   ```bash
   kubectl get targetgroupbindings -n argocd
   kubectl describe targetgroupbindings -n argocd
   ```

3. **Check security groups:**
   - Ensure ALB security group allows traffic to node security group
   - Verify nodes allow traffic from ALB on pod ports

4. **Test direct pod access:**
   ```bash
   kubectl port-forward -n argocd svc/argocd-server 8443:443
   curl -k https://localhost:8443
   ```

### Issue: Domain Not Resolving

**Symptoms:**
- DNS lookup fails
- Browser shows "Can't reach site"

**Solutions:**

1. **Verify Route53 record:**
   ```bash
   aws route53 list-resource-record-sets \
     --hosted-zone-id $(terraform output -raw argocd_route53_zone_id) \
     --query "ResourceRecordSets[?Name=='argocd.example.com.']"
   ```

2. **Check ALB hostname:**
   ```bash
   terraform output argocd_alb_hostname
   ```

3. **Test with dig:**
   ```bash
   dig argocd.example.com @8.8.8.8
   ```

4. **Clear DNS cache:**
   ```bash
   # macOS
   sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder
   
   # Linux
   sudo systemd-resolve --flush-caches
   ```

### Issue: SSL/TLS Errors

**Symptoms:**
- Certificate warnings in browser
- SSL handshake failures

**Solutions:**

1. **Verify certificate ARN in ingress:**
   ```bash
   kubectl get ingress argocd-server -n argocd -o jsonpath='{.metadata.annotations.alb\.ingress\.kubernetes\.io/certificate-arn}'
   ```

2. **Check certificate details:**
   ```bash
   aws acm describe-certificate \
     --certificate-arn $(terraform output -raw argocd_certificate_arn)
   ```

3. **Verify certificate region:**
   - Certificate must be in same region as ALB
   - Check: `terraform output argocd_certificate_arn`

4. **Test SSL connection:**
   ```bash
   openssl s_client -connect argocd.example.com:443 -servername argocd.example.com
   ```

### Issue: Gateway Can't Connect

**Symptoms:**
- Gateway logs show connection errors
- Gateway health check fails

**Solutions:**

1. **Verify Gateway is using ingress URL:**
   ```bash
   terraform output gateway_argocd_server_url
   # Should show: https://argocd.example.com
   ```

2. **Test connectivity from Gateway pod:**
   ```bash
   POD=$(kubectl get pod -n octopus-argocd-gateway -l app.kubernetes.io/name=octopus-argocd-gateway -o jsonpath='{.items[0].metadata.name}')
   kubectl exec -n octopus-argocd-gateway $POD -- curl -I https://argocd.example.com
   ```

3. **Check Gateway logs:**
   ```bash
   kubectl logs -n octopus-argocd-gateway -l app.kubernetes.io/name=octopus-argocd-gateway
   ```

4. **Verify ArgoCD password:**
   ```bash
   kubectl get secret argocd-credentials -n octopus-argocd-gateway -o jsonpath='{.data.password}' | base64 -d
   ```

## Best Practices

### Security

1. **Use HTTPS Only**: Always enable SSL/TLS with valid certificates
2. **Private ALB for Internal**: Use internal ALB for non-public ArgoCD
3. **WAF Integration**: Consider AWS WAF for additional protection
4. **Security Groups**: Restrict ALB ingress to known IPs

### High Availability

1. **Multiple Subnets**: Use at least 2 subnets in different AZs
2. **ArgoCD HA**: Enable Redis HA and multiple replicas
3. **ALB Health Checks**: Configure proper health check paths

### Performance

1. **Target Type**: Use `ip` target type for better performance
2. **Connection Draining**: Configure deregistration delay
3. **Access Logs**: Enable ALB access logs for monitoring

### Cost Optimization

1. **ALB Consolidation**: Use group.name annotation to share ALBs
2. **Idle Timeout**: Configure appropriate idle timeout
3. **Monitoring**: Use CloudWatch to track ALB costs

## Additional Resources

- [AWS Load Balancer Controller](https://kubernetes-sigs.github.io/aws-load-balancer-controller/)
- [ACM Certificate Validation](https://docs.aws.amazon.com/acm/latest/userguide/dns-validation.html)
- [Route53 Documentation](https://docs.aws.amazon.com/route53/)
- [ArgoCD Ingress Setup](https://argo-cd.readthedocs.io/en/stable/operator-manual/ingress/)

## Support

For issues with:
- **AWS Load Balancer Controller**: https://github.com/kubernetes-sigs/aws-load-balancer-controller/issues
- **ArgoCD**: https://github.com/argoproj/argo-cd/issues
- **This Configuration**: Create an issue in your project repository