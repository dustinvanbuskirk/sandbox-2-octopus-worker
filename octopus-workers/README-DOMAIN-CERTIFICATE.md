# Cluster Domain and Certificate Management

This guide explains the centralized domain and wildcard certificate configuration that serves as the foundation for all ingresses in your EKS cluster.

## Overview

The `domain-certificate.tf` file provides:
- ✅ **Cluster-specific domain** (e.g., `voting-app.example.com`)
- ✅ **Wildcard ACM certificate** (e.g., `*.voting-app.example.com`)
- ✅ **Shared ALB configuration** used by ALL ingresses
- ✅ **Template files** for deploying applications
- ✅ **Integration with External DNS** for automatic Route53 management

## Architecture

```
Base Domain: example.com
    │
    ├─ Cluster Domain: voting-app.example.com
    │   │
    │   ├─ Wildcard Certificate: *.voting-app.example.com
    │   │   ├─ Covers: argocd.voting-app.example.com
    │   │   ├─ Covers: vote.voting-app.example.com
    │   │   ├─ Covers: result.voting-app.example.com
    │   │   └─ Covers: ANY subdomain
    │   │
    │   └─ Shared ALB: voting-app-shared-alb
    │       ├─ ArgoCD ingress (priority 5)
    │       ├─ Vote ingress (priority 10)
    │       ├─ Result ingress (priority 20)
    │       └─ All other app ingresses
    │
    └─ External DNS manages all *.voting-app.example.com records
```

## Quick Start

### 1. Configure Domain and Certificate

In `terraform.tfvars`:

```hcl
# Simple approach - uses cluster name as subdomain
base_domain = "example.com"
create_cluster_certificate = true

# Results in:
# - Cluster domain: octopus-workers.example.com
# - Wildcard: *.octopus-workers.example.com
```

Or with custom subdomain:

```hcl
# Environment-specific subdomain
base_domain = "example.com"
cluster_subdomain = "dev"
create_cluster_certificate = true

# Results in:
# - Cluster domain: dev.example.com
# - Wildcard: *.dev.example.com
```

Or fully custom:

```hcl
# Fully custom domain
cluster_domain_name = "voting-app.example.com"
create_cluster_certificate = true

# Results in:
# - Cluster domain: voting-app.example.com
# - Wildcard: *.voting-app.example.com
```

### 2. Apply Terraform

```bash
terraform apply
```

Wait for certificate validation (~5-10 minutes).

### 3. Get Configuration for Applications

```bash
# View complete configuration
terraform output domain_configuration_summary

# Get certificate ARN (use in all Helm charts)
terraform output cluster_certificate_arn

# Get shared ALB group name (use in all Helm charts)
terraform output shared_alb_group_name

# Get cluster domain
terraform output cluster_domain

# Save Helm values template
terraform output -raw helm_shared_alb_values > shared-alb-values.yaml
```

### 4. Deploy Applications

```bash
# Deploy using generated shared values
helm install vote ./charts/vote \
  -f shared-alb-values.yaml \
  --set ingress.alb.groupOrder=10 \
  --set ingress.externalDns.hostname=vote.$(terraform output -raw cluster_domain)
```

## Domain Configuration Options

### Option 1: Cluster Name as Subdomain (Default)

```hcl
base_domain = "example.com"
eks_cluster_name = "voting-app"
```

**Result**: `voting-app.example.com`

**URLs**:
- `https://argocd.voting-app.example.com`
- `https://vote.voting-app.example.com`
- `https://result.voting-app.example.com`

### Option 2: Environment Subdomain

```hcl
base_domain = "example.com"
cluster_subdomain = "dev"
```

**Result**: `dev.example.com`

**URLs**:
- `https://argocd.dev.example.com`
- `https://vote.dev.example.com`
- `https://result.dev.example.com`

### Option 3: Custom Domain

```hcl
cluster_domain_name = "k8s-prod.example.com"
```

**Result**: `k8s-prod.example.com`

**URLs**:
- `https://argocd.k8s-prod.example.com`
- `https://vote.k8s-prod.example.com`
- `https://result.k8s-prod.example.com`

### Option 4: Subdomain Delegation

```hcl
base_domain = "example.com"
cluster_subdomain = "k8s"
create_cluster_domain = true
parent_zone_id = "Z1234567890ABC"  # example.com zone ID
```

**Result**: 
- Creates new zone: `k8s.example.com`
- NS records in `example.com` delegate to `k8s.example.com`
- Full DNS control for cluster

**Benefits**:
- Isolated DNS management
- Can use different DNS providers
- Easier to delete entire cluster (delete zone)

## Certificate Configuration

### Wildcard Certificate Coverage

When you create a wildcard certificate for `*.voting-app.example.com`, it covers:

✅ `argocd.voting-app.example.com`
✅ `vote.voting-app.example.com`
✅ `result.voting-app.example.com`
✅ `api.voting-app.example.com`
✅ `admin.voting-app.example.com`
✅ `any-subdomain.voting-app.example.com`

❌ `voting-app.example.com` (root domain)

**Solution**: The certificate automatically includes the root domain as a SAN.

### Certificate SANs

Add additional domains to the certificate:

```hcl
additional_cert_domains = [
  "api.example.com",      # Different subdomain
  "admin.example.com",    # Another different subdomain
  "legacy.example.com"    # Legacy domain
]
```

### Using Existing Certificate

```hcl
create_cluster_certificate = false
existing_cluster_certificate_arn = "arn:aws:acm:us-east-1:123456789012:certificate/your-wildcard"
```

## Shared ALB Configuration

### Default Configuration

```hcl
# Minimal config - good defaults
base_domain = "example.com"
```

**Automatic configuration**:
- ALB group name: `{cluster_name}-shared-alb`
- Scheme: `internet-facing`
- Certificate: Wildcard cert from domain-certificate.tf

### Custom Configuration

```hcl
base_domain = "example.com"
shared_alb_group_name = "prod-shared-alb"
shared_alb_scheme = "internet-facing"
shared_alb_load_balancer_name = "prod-cluster-alb"
shared_alb_tags = "Environment=Production,Team=Platform"
```

### Internal ALB

```hcl
base_domain = "internal.example.com"
shared_alb_scheme = "internal"
shared_alb_group_name = "internal-shared-alb"
```

## Integration with ArgoCD

### ArgoCD Uses Cluster Domain

ArgoCD automatically integrates:

```hcl
# Configure domain/certificate
base_domain = "example.com"
cluster_subdomain = "k8s"

# Enable ArgoCD ingress
install_argocd = true
argocd_create_ingress = true
argocd_ingress_subdomain = "argocd"  # Optional, defaults to "argocd"
```

**Result**:
- ArgoCD URL: `https://argocd.k8s.example.com`
- Uses wildcard cert: `*.k8s.example.com`
- Joins shared ALB group with priority 5

### ArgoCD with External DNS

```hcl
# Domain and certificate
base_domain = "example.com"
create_cluster_certificate = true

# ArgoCD
install_argocd = true
argocd_create_ingress = true

# External DNS
install_external_dns = true
external_dns_domain_filters = ["example.com"]
```

**What happens**:
1. Terraform creates wildcard cert
2. ArgoCD ingress joins shared ALB group
3. External DNS creates `argocd.{cluster}.example.com` → ALB
4. Applications use same pattern

## Template Files Generated

After `terraform apply`, three template files are created:

### 1. Kubernetes Ingress Template

**File**: `ingress-template-{cluster}.yaml`

Contains:
- Ready-to-use Kubernetes ingress manifests
- Shared ALB annotations pre-configured
- Examples for vote, result applications
- Comments explaining each annotation

**Usage**:
```bash
# Copy template
cp ingress-template-octopus-workers.yaml my-app-ingress.yaml

# Edit: Replace <APP_NAME>, <NAMESPACE>, <SERVICE_NAME>
vim my-app-ingress.yaml

# Apply
kubectl apply -f my-app-ingress.yaml
```

### 2. Helm Shared Values

**File**: `helm-shared-alb-values-{cluster}.yaml`

Contains:
- Helm values for shared ALB configuration
- Pre-configured with cluster certificate
- Ready to use with any Helm chart

**Usage**:
```bash
helm install myapp ./charts/myapp \
  -f helm-shared-alb-values-octopus-workers.yaml \
  --set ingress.alb.groupOrder=10 \
  --set ingress.externalDns.hostname=myapp.octopus-workers.example.com
```

### 3. Cluster Configuration

**File**: `cluster-domain-config-{cluster}.txt`

Contains:
- Complete cluster configuration summary
- URLs for all common applications
- Verification commands
- Cost breakdown
- Quick start guide

## Verification

### Check Domain Configuration

```bash
# View cluster domain
terraform output cluster_domain

# View wildcard domain
terraform output cluster_wildcard_domain

# View complete configuration
terraform output domain_configuration_summary
```

### Verify Certificate

```bash
# Get certificate ARN
terraform output cluster_certificate_arn

# Check certificate status (should be ISSUED)
terraform output cluster_certificate_status

# View covered domains
terraform output cluster_certificate_domains

# Verify with AWS CLI
aws acm describe-certificate \
  --certificate-arn $(terraform output -raw cluster_certificate_arn) \
  --query 'Certificate.{Status:Status,Domain:DomainName,SANs:SubjectAlternativeNames}'
```

### Verify Shared ALB

```bash
# Get ALB group name
terraform output shared_alb_group_name

# Get complete ALB configuration
terraform output shared_alb_configuration

# List all ingresses using shared ALB
kubectl get ingress -A -o custom-columns=NAME:.metadata.name,GROUP:.metadata.annotations.alb\\.ingress\\.kubernetes\\.io/group\\.name
```

## Deployment Examples

### Example 1: Vote Application

```bash
helm install vote ./charts/vote \
  -f helm-shared-alb-values-$(terraform output -raw eks_cluster_name).yaml \
  --set image.repository=YOUR_ECR/vote \
  --set image.tag=v1.0.0 \
  --set ingress.alb.groupOrder=10 \
  --set ingress.externalDns.hostname=vote.$(terraform output -raw cluster_domain) \
  --namespace voting-app \
  --create-namespace
```

**Result**: `https://vote.{cluster-domain}`

### Example 2: Result Application

```bash
helm install result ./charts/result \
  -f helm-shared-alb-values-$(terraform output -raw eks_cluster_name).yaml \
  --set image.repository=YOUR_ECR/result \
  --set image.tag=v1.0.0 \
  --set ingress.alb.groupOrder=20 \
  --set ingress.externalDns.hostname=result.$(terraform output -raw cluster_domain) \
  --namespace voting-app
```

**Result**: `https://result.{cluster-domain}`

### Example 3: API Service

```bash
helm install api ./charts/api \
  -f helm-shared-alb-values-$(terraform output -raw eks_cluster_name).yaml \
  --set ingress.alb.groupOrder=30 \
  --set ingress.externalDns.hostname=api.$(terraform output -raw cluster_domain) \
  --namespace api
```

**Result**: `https://api.{cluster-domain}`

## Multi-Environment Setup

### Development Environment

```hcl
# dev.tfvars
base_domain = "example.com"
cluster_subdomain = "dev"
eks_cluster_name = "voting-app-dev"
```

**Result**: `*.dev.example.com`
- `argocd.dev.example.com`
- `vote.dev.example.com`

### Staging Environment

```hcl
# staging.tfvars
base_domain = "example.com"
cluster_subdomain = "staging"
eks_cluster_name = "voting-app-staging"
```

**Result**: `*.staging.example.com`
- `argocd.staging.example.com`
- `vote.staging.example.com`

### Production Environment

```hcl
# prod.tfvars
base_domain = "example.com"
cluster_subdomain = "prod"
eks_cluster_name = "voting-app-prod"
# Or use custom domain
# cluster_domain_name = "voting-app.example.com"
```

**Result**: `*.prod.example.com` or `*.voting-app.example.com`
- `argocd.prod.example.com`
- `vote.prod.example.com`

## Benefits

### 1. Single Source of Truth

All domain/certificate configuration in one place:
- Domain naming
- Certificate creation
- ALB group configuration
- Shared across ArgoCD and all applications

### 2. Automatic Certificate Coverage

One wildcard certificate covers:
- ArgoCD
- All applications
- Any future applications
- No per-app certificate requests

### 3. Consistent Configuration

All applications use:
- Same domain pattern
- Same certificate
- Same ALB group
- Same configuration templates

### 4. Easy to Deploy

```bash
# One template file works for ALL apps
helm install <any-app> ./charts/<any-app> \
  -f shared-alb-values.yaml \
  --set ingress.alb.groupOrder=<priority>
```

### 5. Cost Optimization

- One wildcard certificate (FREE)
- One shared ALB ($16/month)
- One Route53 zone ($0.50/month)
- **Total**: ~$17/month (regardless of app count)

## Use Cases

### Use Case 1: Voting App Demo

```hcl
base_domain = "example.com"
cluster_subdomain = "voting"
```

**Applications**:
- `vote.voting.example.com`
- `result.voting.example.com`
- `argocd.voting.example.com`

### Use Case 2: Multi-Tenant SaaS

```hcl
base_domain = "saas.example.com"
cluster_subdomain = "prod"
```

**Applications**:
- `customer1.prod.saas.example.com`
- `customer2.prod.saas.example.com`
- `api.prod.saas.example.com`

### Use Case 3: Microservices Platform

```hcl
cluster_domain_name = "services.example.com"
```

**Applications**:
- `auth.services.example.com`
- `users.services.example.com`
- `orders.services.example.com`
- `payments.services.example.com`

## Troubleshooting

### Certificate Not Validating

```bash
# Check certificate status
terraform output cluster_certificate_status

# View validation records
aws route53 list-resource-record-sets \
  --hosted-zone-id $(terraform output -raw cluster_route53_zone_id) \
  --query "ResourceRecordSets[?Type=='CNAME']"

# Describe certificate
aws acm describe-certificate \
  --certificate-arn $(terraform output -raw cluster_certificate_arn)
```

**Common issues**:
- DNS propagation delay (5-10 minutes)
- Validation CNAME records not created
- Wrong Route53 zone

### Domain Not Resolving

```bash
# Check cluster domain
terraform output cluster_domain

# Test resolution
nslookup argocd.$(terraform output -raw cluster_domain)

# Check zone name servers
terraform output cluster_route53_name_servers
```

### Wrong Certificate in Ingress

```bash
# Verify certificate ARN
terraform output cluster_certificate_arn

# Check what ingress is using
kubectl get ingress argocd-server -n argocd \
  -o jsonpath='{.metadata.annotations.alb\.ingress\.kubernetes\.io/certificate-arn}'

# Should match
```

## Migration Guide

### From Existing Setup

If you have existing ingresses with dedicated ALBs:

**Before**:
```yaml
annotations:
  alb.ingress.kubernetes.io/certificate-arn: arn:aws:acm:...:certificate/app1-cert
  # No group.name - creates own ALB
```

**After**:
```yaml
annotations:
  alb.ingress.kubernetes.io/group.name: voting-app-shared-alb
  alb.ingress.kubernetes.io/group.order: "10"
  alb.ingress.kubernetes.io/certificate-arn: arn:aws:acm:...:certificate/wildcard-cert
```

**Migration**:
1. Update ingress with shared ALB annotations
2. Apply changes
3. New shared ALB created
4. Old dedicated ALB deleted
5. DNS updated (via External DNS or manually)

## Best Practices

### 1. Use Cluster Subdomain

```hcl
base_domain = "example.com"
cluster_subdomain = "prod"  # or "dev", "staging"
```

Benefits:
- Clear environment separation
- Easy to manage multiple clusters
- Predictable domain structure

### 2. Enable Certificate Creation

```hcl
create_cluster_certificate = true
```

Benefits:
- Automatic wildcard coverage
- No manual certificate requests
- Automatic renewal

### 3. Use Subdomain Delegation for Production

```hcl
create_cluster_domain = true
parent_zone_id = "Z1234567890ABC"
```

Benefits:
- Isolated DNS management
- Different DNS providers possible
- Easier cluster deletion

### 4. Generate Template Files

```hcl
create_ingress_templates = true
```

Benefits:
- Ready-to-use templates
- Documentation
- Consistency across team

### 5. Document Your URLs

Keep track of:
- Base domain
- Cluster domain
- Application URLs
- Priority assignments

## Outputs Reference

### Essential Outputs

```bash
# Domain configuration
terraform output cluster_domain                 # Full cluster domain
terraform output cluster_wildcard_domain        # Wildcard domain
terraform output cluster_route53_zone_id        # Route53 zone ID

# Certificate configuration
terraform output cluster_certificate_arn        # USE THIS IN HELM CHARTS
terraform output cluster_certificate_status     # Verify: ISSUED

# Shared ALB configuration
terraform output shared_alb_group_name          # USE THIS IN HELM CHARTS
terraform output shared_alb_scheme              # internet-facing or internal
terraform output shared_alb_configuration       # Complete config

# Templates and guides
terraform output helm_shared_alb_values         # Helm values template
terraform output kubernetes_ingress_template    # Kubernetes manifest template
terraform output application_deployment_guide   # Quick start guide
terraform output example_helm_deployments       # Example commands
```

## Cost Comparison

### Scenario: 10 Applications

**Without Domain/Certificate Management**:
- 10 certificates (some providers charge)
- 10 ALBs × $16 = $160/month
- Manual DNS for each app
- **Total**: ~$160+/month

**With Domain/Certificate Management**:
- 1 wildcard certificate (FREE)
- 1 shared ALB × $16 = $16/month
- Automatic DNS (External DNS)
- **Total**: ~$17/month
- **Savings**: ~$143/month (89%)

## Security Considerations

### 1. Wildcard Certificate Scope

**Pros**:
- Covers all subdomains
- No per-app certificate management
- Automatic coverage for new apps

**Cons**:
- If certificate is compromised, affects all apps
- Cannot revoke for single app

**Mitigation**:
- Use AWS Certificate Manager (secure)
- Monitor certificate usage
- Implement WAF rules

### 2. Shared ALB

**Pros**:
- Centralized security controls
- Single WAF configuration
- Unified monitoring

**Cons**:
- ALB compromise affects all apps
- No network-level isolation

**Mitigation**:
- Use ALB access logs
- Enable WAF
- Implement security groups

### 3. DNS Management

**With External DNS**:
- IRSA authentication (no keys)
- TXT ownership tracking
- Automatic management

**Manual**:
- Full control
- No automation risks
- More operational overhead

## References

- [ACM Wildcard Certificates](https://docs.aws.amazon.com/acm/latest/userguide/acm-certificate.html)
- [Route53 Subdomain Delegation](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/CreatingNewSubdomain.html)
- [ALB Grouping](ALB-GROUPING-GUIDE.md)
- [External DNS](README-EXTERNAL-DNS.md)

## Support

For issues with:
- **Domain Configuration**: Check base_domain and cluster_subdomain variables
- **Certificate**: Verify ACM certificate status and validation
- **Shared ALB**: See ALB-GROUPING-GUIDE.md
- **External DNS**: See README-EXTERNAL-DNS.md