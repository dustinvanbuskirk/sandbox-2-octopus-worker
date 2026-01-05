# External DNS Integration Guide

This guide covers setting up External DNS for automatic Route53 DNS management in your EKS cluster.

## Table of Contents
- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Quick Start](#quick-start)
- [Configuration Options](#configuration-options)
- [Usage Examples](#usage-examples)
- [Integration with Other Components](#integration-with-other-components)
- [Troubleshooting](#troubleshooting)

## Overview

External DNS automatically manages DNS records in Route53 based on Kubernetes resources (Services, Ingresses). When you create a Service or Ingress with the appropriate annotations, External DNS creates corresponding DNS records in Route53.

### Key Features

- **Automatic DNS Management**: Create/update/delete DNS records automatically
- **Multiple Sources**: Supports Services, Ingresses, and other Kubernetes resources
- **Ownership Tracking**: Uses TXT records to track which records it manages
- **Policy Control**: Choose between `sync` (full management) or `upsert-only` (no deletion)
- **Domain Filtering**: Restrict to specific domains or Route53 zones
- **IRSA Integration**: Secure AWS access via IAM Roles for Service Accounts

## Prerequisites

1. **EKS Cluster**: Running EKS cluster (created or existing)
2. **Route53 Hosted Zone**: Domain managed in Route53
3. **OIDC Provider**: Enabled on EKS cluster (automatic with this Terraform)
4. **AWS Load Balancer Controller** (optional): For automatic ingress DNS

## Quick Start

### 1. Enable External DNS

Add to your `terraform.tfvars`:

```hcl
# Enable External DNS
install_external_dns = true

# Configure domain filtering (recommended)
external_dns_domain_filters = ["example.com"]

# Or restrict to specific zones
external_dns_zone_id_filters = ["Z1234567890ABC"]

# Start in dry-run mode (recommended for first install)
external_dns_dry_run = true
```

### 2. Apply Configuration

```bash
terraform apply
```

### 3. Verify Installation

```bash
# Check pods
kubectl get pods -n external-dns

# View logs
kubectl logs -n external-dns -l app.kubernetes.io/name=external-dns --tail=50

# Check IRSA configuration
kubectl get sa external-dns -n external-dns -o yaml
```

### 4. Test with a Service

```bash
kubectl apply -f - <<EOF
apiVersion: v1
kind: Service
metadata:
  name: test-dns
  annotations:
    external-dns.alpha.kubernetes.io/hostname: test.example.com
spec:
  type: LoadBalancer
  ports:
  - port: 80
    targetPort: 80
  selector:
    app: test
EOF

# Watch External DNS create the record
kubectl logs -n external-dns -l app.kubernetes.io/name=external-dns --follow
```

### 5. Disable Dry-Run

Once verified, disable dry-run mode:

```hcl
external_dns_dry_run = false
```

```bash
terraform apply
```

## Configuration Options

### Policy Modes

**Sync Mode (Default)**
```hcl
external_dns_policy = "sync"
```
- Creates, updates, AND deletes DNS records
- Full lifecycle management
- **Caution**: Will delete records when resources are removed

**Upsert-Only Mode**
```hcl
external_dns_policy = "upsert-only"
```
- Only creates and updates records
- Never deletes records
- Manual cleanup required
- Safer for production

### Domain Filtering

**Filter by Domain**
```hcl
external_dns_domain_filters = ["example.com", "app.example.com"]
```
- Only manages records in specified domains
- Prevents accidental changes to other domains

**Filter by Zone ID**
```hcl
external_dns_zone_id_filters = ["Z1234567890ABC", "Z0987654321XYZ"]
```
- Only manages specified Route53 zones
- More restrictive than domain filtering

### Source Configuration

**Watch Specific Resources**
```hcl
external_dns_sources = ["service", "ingress"]
```

Available sources:
- `service` - Kubernetes Services (LoadBalancer, NodePort)
- `ingress` - Kubernetes Ingresses
- `istio-gateway` - Istio Gateways
- `istio-virtualservice` - Istio VirtualServices
- `contour-httpproxy` - Contour HTTPProxy

### Update Interval

```hcl
external_dns_interval = "1m"  # Check every minute
# or
external_dns_interval = "5m"  # Check every 5 minutes
```

### Ownership Tracking

```hcl
external_dns_txt_owner_id = "my-cluster"  # Unique ID for this instance
external_dns_txt_prefix   = "external-dns-"  # Prefix for TXT records
```

## Usage Examples

### Example 1: Simple LoadBalancer Service

```yaml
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
    targetPort: 8080
  selector:
    app: my-app
```

**Result**: Creates an A record `myapp.example.com` pointing to the LoadBalancer

### Example 2: Ingress with Automatic DNS (Shared ALB)

**Best Practice: Use ALB Grouping to Share One ALB**

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: my-app
  annotations:
    # Share ALB across all ingresses in cluster
    alb.ingress.kubernetes.io/group.name: shared-alb
    alb.ingress.kubernetes.io/scheme: internet-facing
    alb.ingress.kubernetes.io/target-type: ip
    alb.ingress.kubernetes.io/listen-ports: '[{"HTTPS":443}]'
    alb.ingress.kubernetes.io/certificate-arn: arn:aws:acm:us-east-1:123456789012:certificate/xxxxx
    # External DNS creates Route53 record
    external-dns.alpha.kubernetes.io/hostname: myapp.example.com
spec:
  ingressClassName: alb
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
```

**Result**: Creates an A record `myapp.example.com` pointing to the shared ALB

### Example 3: Multiple Hostnames

```yaml
apiVersion: v1
kind: Service
metadata:
  name: my-app
  annotations:
    external-dns.alpha.kubernetes.io/hostname: app1.example.com,app2.example.com,app3.example.com
spec:
  type: LoadBalancer
  ports:
  - port: 80
  selector:
    app: my-app
```

**Result**: Creates three A records, all pointing to the same LoadBalancer

### Example 4: Custom TTL

```yaml
apiVersion: v1
kind: Service
metadata:
  name: my-app
  annotations:
    external-dns.alpha.kubernetes.io/hostname: myapp.example.com
    external-dns.alpha.kubernetes.io/ttl: "60"  # 60 seconds TTL
spec:
  type: LoadBalancer
  ports:
  - port: 80
  selector:
    app: my-app
```

**Result**: Creates an A record with 60-second TTL (default is 300)

### Example 5: CNAME Record

```yaml
apiVersion: v1
kind: Service
metadata:
  name: my-app
  annotations:
    external-dns.alpha.kubernetes.io/hostname: myapp.example.com
    external-dns.alpha.kubernetes.io/target: my-alb-1234567890.us-east-1.elb.amazonaws.com
spec:
  type: LoadBalancer
  ports:
  - port: 80
  selector:
    app: my-app
```

**Result**: Creates a CNAME record instead of an A record

## Integration with Other Components

### ALB Grouping Strategy (Recommended for Cost Optimization)

**Problem**: Each Kubernetes Ingress creates a separate ALB by default (~$16/month each)

**Solution**: Use `alb.ingress.kubernetes.io/group.name` to share one ALB across all ingresses

#### Shared ALB Configuration

Create a base configuration for all ingresses:

```yaml
# Base ingress for shared ALB
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: app1
  namespace: default
  annotations:
    # ============================================
    # ALB Grouping - CRITICAL FOR COST SAVINGS
    # ============================================
    alb.ingress.kubernetes.io/group.name: shared-cluster-alb
    alb.ingress.kubernetes.io/group.order: '10'
    
    # ALB Configuration
    alb.ingress.kubernetes.io/scheme: internet-facing
    alb.ingress.kubernetes.io/target-type: ip
    alb.ingress.kubernetes.io/listen-ports: '[{"HTTPS":443}, {"HTTP":80}]'
    alb.ingress.kubernetes.io/ssl-redirect: '443'
    
    # SSL Certificate (use wildcard or specific cert)
    alb.ingress.kubernetes.io/certificate-arn: arn:aws:acm:us-east-1:123456789012:certificate/xxxxx
    
    # Health Check
    alb.ingress.kubernetes.io/healthcheck-path: /health
    alb.ingress.kubernetes.io/healthcheck-protocol: HTTP
    alb.ingress.kubernetes.io/success-codes: '200'
    
    # External DNS
    external-dns.alpha.kubernetes.io/hostname: app1.example.com
spec:
  ingressClassName: alb
  rules:
  - host: app1.example.com
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: app1-service
            port:
              number: 80
---
# Additional apps use the SAME group.name
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: app2
  namespace: default
  annotations:
    # Same group.name = shares ALB with app1
    alb.ingress.kubernetes.io/group.name: shared-cluster-alb
    alb.ingress.kubernetes.io/group.order: '20'
    external-dns.alpha.kubernetes.io/hostname: app2.example.com
spec:
  ingressClassName: alb
  rules:
  - host: app2.example.com
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: app2-service
            port:
              number: 80
```

#### Group Order and Priority

Use `group.order` to control rule priority (lower number = higher priority):

```yaml
annotations:
  alb.ingress.kubernetes.io/group.name: shared-cluster-alb
  alb.ingress.kubernetes.io/group.order: '10'  # Higher priority
```

**Order matters for**:
- Conflicting path rules
- Wildcard routes
- Default backends

#### Cost Comparison

**Without ALB Grouping** (5 apps):
- 5 separate ALBs × $16/month = **$80/month**
- Plus data transfer costs per ALB

**With ALB Grouping** (5 apps):
- 1 shared ALB × $16/month = **$16/month**
- Single data transfer cost
- **Savings: $64/month (80%)**

#### Wildcard Certificate Strategy

Use a wildcard ACM certificate for all apps:

```hcl
# Request wildcard certificate
resource "aws_acm_certificate" "wildcard" {
  domain_name               = "*.example.com"
  subject_alternative_names = ["example.com"]
  validation_method         = "DNS"
}
```

Then reference in all ingresses:

```yaml
annotations:
  alb.ingress.kubernetes.io/certificate-arn: arn:aws:acm:us-east-1:123456789012:certificate/wildcard-xxxxx
```

#### Complete Example: Multi-App Shared ALB

```yaml
---
# App 1: Frontend
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: frontend
  annotations:
    alb.ingress.kubernetes.io/group.name: shared-cluster-alb
    alb.ingress.kubernetes.io/group.order: '10'
    alb.ingress.kubernetes.io/scheme: internet-facing
    alb.ingress.kubernetes.io/target-type: ip
    alb.ingress.kubernetes.io/certificate-arn: arn:aws:acm:us-east-1:123456789012:certificate/wildcard
    external-dns.alpha.kubernetes.io/hostname: app.example.com
spec:
  ingressClassName: alb
  rules:
  - host: app.example.com
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: frontend
            port:
              number: 80
---
# App 2: API
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: api
  annotations:
    alb.ingress.kubernetes.io/group.name: shared-cluster-alb
    alb.ingress.kubernetes.io/group.order: '20'
    external-dns.alpha.kubernetes.io/hostname: api.example.com
spec:
  ingressClassName: alb
  rules:
  - host: api.example.com
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: api
            port:
              number: 8080
---
# App 3: Admin
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: admin
  annotations:
    alb.ingress.kubernetes.io/group.name: shared-cluster-alb
    alb.ingress.kubernetes.io/group.order: '30'
    external-dns.alpha.kubernetes.io/hostname: admin.example.com
spec:
  ingressClassName: alb
  rules:
  - host: admin.example.com
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: admin
            port:
              number: 3000
---
# App 4: Docs
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: docs
  annotations:
    alb.ingress.kubernetes.io/group.name: shared-cluster-alb
    alb.ingress.kubernetes.io/group.order: '40'
    external-dns.alpha.kubernetes.io/hostname: docs.example.com
spec:
  ingressClassName: alb
  rules:
  - host: docs.example.com
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: docs
            port:
              number: 8000
```

**Result**: 
- One ALB handles all 4 apps
- External DNS creates 4 DNS records, all pointing to the same ALB
- ALB uses host-based routing to direct traffic to correct service
- Total cost: ~$16/month for ALB (instead of ~$64/month)

### Integration with Other Components

### With ArgoCD Ingress

External DNS works seamlessly with ArgoCD ALB ingress:

```hcl
# terraform.tfvars
install_argocd               = true
argocd_create_ingress        = true
argocd_route53_zone_name     = "example.com"
argocd_ingress_subdomain     = "argocd"

# Enable External DNS
install_external_dns         = true
external_dns_domain_filters  = ["example.com"]
```

The ArgoCD ingress already creates Route53 records via Terraform, but External DNS can manage additional DNS records for other services.

### With AWS Load Balancer Controller

External DNS automatically detects ALB hostnames from Ingress resources.

#### Single ALB for Multiple Ingresses (Recommended)

Use `alb.ingress.kubernetes.io/group.name` to share one ALB across multiple ingresses:

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: my-app
  annotations:
    # Share a single ALB across all ingresses
    alb.ingress.kubernetes.io/group.name: shared-alb
    alb.ingress.kubernetes.io/scheme: internet-facing
    alb.ingress.kubernetes.io/target-type: ip
    alb.ingress.kubernetes.io/listen-ports: '[{"HTTPS":443}]'
    # External DNS creates the Route53 record
    external-dns.alpha.kubernetes.io/hostname: myapp.example.com
spec:
  ingressClassName: alb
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
---
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: another-app
  annotations:
    # Same group.name = shares the same ALB
    alb.ingress.kubernetes.io/group.name: shared-alb
    alb.ingress.kubernetes.io/scheme: internet-facing
    alb.ingress.kubernetes.io/target-type: ip
    external-dns.alpha.kubernetes.io/hostname: another.example.com
spec:
  ingressClassName: alb
  rules:
  - host: another.example.com
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: another-app
            port:
              number: 80
```

**Result**: Both ingresses share one ALB, External DNS creates DNS records for both hostnames pointing to the same ALB.

#### Separate ALB per Ingress (Not Recommended - Costly)

Without `group.name`, each ingress creates its own ALB (~$16/month each):

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: my-app
  annotations:
    alb.ingress.kubernetes.io/scheme: internet-facing
    external-dns.alpha.kubernetes.io/hostname: myapp.example.com
spec:
  ingressClassName: alb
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
```

### With Octopus ArgoCD Gateway

If you're running the Gateway with a LoadBalancer:

```yaml
apiVersion: v1
kind: Service
metadata:
  name: octopus-argocd-gateway
  namespace: octopus-argocd-gateway
  annotations:
    external-dns.alpha.kubernetes.io/hostname: gateway.example.com
spec:
  type: LoadBalancer
  ports:
  - port: 8080
  selector:
    app.kubernetes.io/name: octopus-argocd-gateway
```

## Scenarios

### Scenario 1: Single Domain, Sync Policy

```hcl
install_external_dns        = true
external_dns_domain_filters = ["example.com"]
external_dns_policy         = "sync"
external_dns_dry_run        = false
```

**Use for**: Production environment with full DNS lifecycle management

### Scenario 2: Multiple Domains, Upsert-Only

```hcl
install_external_dns        = true
external_dns_domain_filters = ["example.com", "app.example.com"]
external_dns_policy         = "upsert-only"
external_dns_dry_run        = false
```

**Use for**: Safer production setup where manual DNS cleanup is preferred

### Scenario 3: Specific Zones, Dry-Run

```hcl
install_external_dns           = true
external_dns_zone_id_filters   = ["Z1234567890ABC"]
external_dns_dry_run           = true
external_dns_log_level         = "debug"
```

**Use for**: Testing and validation before enabling changes

### Scenario 4: All Resources, Production

```hcl
install_external_dns = true
external_dns_domain_filters = ["example.com"]
external_dns_sources = [
  "service",
  "ingress",
  "istio-gateway",
  "istio-virtualservice"
]
external_dns_policy         = "sync"
external_dns_replica_count  = 2  # HA configuration
```

**Use for**: Production with multiple resource types and high availability

## Troubleshooting

### Issue: DNS Records Not Created

**Symptoms**: Service/Ingress created but no DNS record in Route53

**Solutions**:

1. **Check External DNS logs**:
```bash
kubectl logs -n external-dns -l app.kubernetes.io/name=external-dns --tail=100
```

2. **Verify annotation exists**:
```bash
kubectl get service <name> -o yaml | grep external-dns
```

3. **Check domain/zone filters**:
```bash
terraform output external_dns_domain_filters
terraform output external_dns_zone_id_filters
```

4. **Verify IAM permissions**:
```bash
kubectl exec -n external-dns \
  $(kubectl get pod -n external-dns -l app.kubernetes.io/name=external-dns -o jsonpath='{.items[0].metadata.name}') \
  -- aws route53 list-hosted-zones
```

### Issue: Permission Denied

**Symptoms**: External DNS logs show `AccessDenied` errors

**Solutions**:

1. **Verify IRSA annotation**:
```bash
kubectl get sa external-dns -n external-dns -o jsonpath='{.metadata.annotations.eks\.amazonaws\.com/role-arn}'
```

2. **Check IAM role trust policy**:
```bash
terraform output external_dns_irsa_role_arn
aws iam get-role --role-name external-dns-controller-role
```

3. **Verify Route53 permissions**:
```bash
aws iam get-policy-version \
  --policy-arn $(terraform output -raw external_dns_irsa_role_arn | sed 's|role|policy|') \
  --version-id v1
```

### Issue: Wrong Hosted Zone

**Symptoms**: DNS record created in wrong zone

**Solutions**:

1. **Check available zones**:
```bash
aws route53 list-hosted-zones
```

2. **Update zone filters**:
```hcl
external_dns_zone_id_filters = ["Z1234567890ABC"]  # Correct zone
```

3. **Check domain filters match zone**:
```hcl
external_dns_domain_filters = ["example.com"]  # Must match zone domain
```

### Issue: DNS Not Updating

**Symptoms**: Changes to Service/Ingress don't update DNS

**Solutions**:

1. **Check update interval**:
```bash
terraform output external_dns_configuration | grep interval
```

2. **Verify TXT ownership**:
```bash
aws route53 list-resource-record-sets --hosted-zone-id <zone-id> \
  --query "ResourceRecordSets[?Type=='TXT']"
```

3. **Check for TXT owner ID conflicts**:
- Multiple External DNS instances with same `txt_owner_id`
- Set unique ID per cluster

### Issue: Dry-Run Mode Enabled

**Symptoms**: Logs show changes but nothing happens in Route53

**Solution**:
```bash
# Check current mode
terraform output external_dns_configuration | grep dry_run

# Disable dry-run
# In terraform.tfvars:
external_dns_dry_run = false

# Apply
terraform apply
```

### Issue: Record Conflicts

**Symptoms**: External DNS logs warn about conflicting records

**Solutions**:

1. **Use unique TXT owner IDs**:
```hcl
external_dns_txt_owner_id = "cluster-prod"  # Unique per cluster
```

2. **Check existing TXT records**:
```bash
aws route53 list-resource-record-sets --hosted-zone-id <zone-id> \
  --query "ResourceRecordSets[?Type=='TXT' && contains(Name, 'external-dns')]"
```

3. **Clean up orphaned TXT records** if changing owner ID

## Best Practices

### 1. Start with Dry-Run

Always test first:
```hcl
external_dns_dry_run = true
```

### 2. Use Domain/Zone Filters

Prevent accidental changes:
```hcl
external_dns_domain_filters = ["example.com"]
# or
external_dns_zone_id_filters = ["Z1234567890ABC"]
```

### 3. Use Upsert-Only in Production

Safer than full sync:
```hcl
external_dns_policy = "upsert-only"
```

### 4. Monitor Logs

Set up log aggregation:
```bash
kubectl logs -n external-dns -l app.kubernetes.io/name=external-dns --follow
```

### 5. Use Unique TXT Owner IDs

Prevent conflicts:
```hcl
external_dns_txt_owner_id = "${var.eks_cluster_name}"
```

### 6. Set Appropriate TTLs

Balance speed vs caching:
```yaml
annotations:
  external-dns.alpha.kubernetes.io/ttl: "60"  # Low TTL for frequent changes
```

### 7. Enable HA for Production

```hcl
external_dns_replica_count = 2
```

## Cost Considerations

- **Route53 Charges**: $0.50/month per hosted zone + $0.40/million queries
- **DNS Queries**: Charges apply for DNS lookups
- **TXT Records**: External DNS creates TXT records for ownership (included in record count)
- **External DNS**: No cost (open source)

## Security Considerations

1. **Least Privilege IAM**: Only grant access to specific zones
2. **Zone Filtering**: Use `zone_id_filters` for strictest control
3. **TXT Ownership**: Prevents accidental record overwrites
4. **Dry-Run Testing**: Test changes before applying
5. **IRSA**: No long-lived credentials needed

## Additional Resources

- [External DNS Documentation](https://github.com/kubernetes-sigs/external-dns)
- [External DNS Annotations](https://github.com/kubernetes-sigs/external-dns/blob/master/docs/annotations/annotations.md)
- [Route53 Pricing](https://aws.amazon.com/route53/pricing/)
- [AWS Load Balancer Controller](https://kubernetes-sigs.github.io/aws-load-balancer-controller/)

## Support

For issues with:
- **External DNS**: https://github.com/kubernetes-sigs/external-dns/issues
- **Route53**: https://docs.aws.amazon.com/route53/
- **This Configuration**: Create an issue in your project repository