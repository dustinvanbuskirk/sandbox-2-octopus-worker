# ALB Grouping with External DNS - Complete Guide

## Overview

This guide explains how to use ALB grouping with External DNS to serve all cluster ingress traffic through a **single Application Load Balancer**, dramatically reducing costs and simplifying management.

## The Problem

**Default Behavior** (Without Grouping):
```yaml
# This creates its own ALB (~$16/month)
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: app1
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
            name: app1
            port:
              number: 80
---
# This ALSO creates its own ALB (~$16/month)
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: app2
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
            name: app2
            port:
              number: 80
```

**Result**: 2 ALBs × $16/month = **$32/month** (plus data transfer costs)

## The Solution: ALB Grouping

**With `group.name` Annotation**:
```yaml
# Shares one ALB
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: app1
  annotations:
    alb.ingress.kubernetes.io/group.name: shared-alb  # KEY ANNOTATION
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
            name: app1
            port:
              number: 80
---
# Shares the SAME ALB
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: app2
  annotations:
    alb.ingress.kubernetes.io/group.name: shared-alb  # SAME GROUP NAME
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
            name: app2
            port:
              number: 80
```

**Result**: 1 ALB × $16/month = **$16/month** (50% savings)

## Quick Start

### 1. Create Shared ALB Configuration

Create a file `shared-alb-config.yaml`:

```yaml
# Shared ALB configuration for all cluster ingresses
apiVersion: v1
kind: ConfigMap
metadata:
  name: shared-alb-config
  namespace: default
data:
  group.name: "cluster-shared-alb"
  scheme: "internet-facing"
  target-type: "ip"
  certificate-arn: "arn:aws:acm:us-east-1:123456789012:certificate/wildcard-xxxxx"
```

### 2. Apply to All Ingresses

**Base Template**:
```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: <APP_NAME>
  namespace: <NAMESPACE>
  annotations:
    # ============================================
    # ALB Grouping - Required for shared ALB
    # ============================================
    alb.ingress.kubernetes.io/group.name: cluster-shared-alb
    alb.ingress.kubernetes.io/group.order: '<ORDER>'  # 10, 20, 30, etc.
    
    # ============================================
    # ALB Configuration (inherit from first ingress)
    # ============================================
    alb.ingress.kubernetes.io/scheme: internet-facing
    alb.ingress.kubernetes.io/target-type: ip
    alb.ingress.kubernetes.io/listen-ports: '[{"HTTPS":443}, {"HTTP":80}]'
    alb.ingress.kubernetes.io/ssl-redirect: '443'
    alb.ingress.kubernetes.io/certificate-arn: arn:aws:acm:us-east-1:123456789012:certificate/xxxxx
    
    # ============================================
    # External DNS - Automatic Route53 records
    # ============================================
    external-dns.alpha.kubernetes.io/hostname: <APP_NAME>.example.com
    
    # ============================================
    # Optional: Health checks
    # ============================================
    alb.ingress.kubernetes.io/healthcheck-path: /health
    alb.ingress.kubernetes.io/healthcheck-interval-seconds: '15'
    alb.ingress.kubernetes.io/healthcheck-timeout-seconds: '5'
    alb.ingress.kubernetes.io/success-codes: '200'
    
spec:
  ingressClassName: alb
  rules:
  - host: <APP_NAME>.example.com
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: <SERVICE_NAME>
            port:
              number: <PORT>
```

### 3. Deploy Multiple Apps

```bash
# App 1
cat <<EOF | kubectl apply -f -
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: vote-app
  annotations:
    alb.ingress.kubernetes.io/group.name: cluster-shared-alb
    alb.ingress.kubernetes.io/group.order: '10'
    alb.ingress.kubernetes.io/scheme: internet-facing
    alb.ingress.kubernetes.io/target-type: ip
    alb.ingress.kubernetes.io/certificate-arn: arn:aws:acm:us-east-1:123456789012:certificate/xxxxx
    external-dns.alpha.kubernetes.io/hostname: vote.example.com
spec:
  ingressClassName: alb
  rules:
  - host: vote.example.com
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: vote
            port:
              number: 80
EOF

# App 2
cat <<EOF | kubectl apply -f -
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: result-app
  annotations:
    alb.ingress.kubernetes.io/group.name: cluster-shared-alb
    alb.ingress.kubernetes.io/group.order: '20'
    external-dns.alpha.kubernetes.io/hostname: result.example.com
spec:
  ingressClassName: alb
  rules:
  - host: result.example.com
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: result
            port:
              number: 80
EOF
```

### 4. Verify Shared ALB

```bash
# Check ALB was created (should see only ONE)
aws elbv2 describe-load-balancers \
  --query 'LoadBalancers[?contains(LoadBalancerName, `k8s-clustershar`)].{Name:LoadBalancerName,DNS:DNSName,State:State.Code}' \
  --output table

# Check both ingresses
kubectl get ingress

# Check both DNS records
nslookup vote.example.com
nslookup result.example.com
# Both should resolve to the SAME ALB
```

## Group Order Priority

The `group.order` annotation controls rule priority (lower number = higher priority).

### Example: Wildcard with Specific Routes

```yaml
---
# Specific route - HIGHER priority (order: 10)
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: api
  annotations:
    alb.ingress.kubernetes.io/group.name: cluster-shared-alb
    alb.ingress.kubernetes.io/group.order: '10'
    external-dns.alpha.kubernetes.io/hostname: api.example.com
spec:
  ingressClassName: alb
  rules:
  - host: api.example.com
    http:
      paths:
      - path: /v1
        pathType: Prefix
        backend:
          service:
            name: api-v1
            port:
              number: 8080
---
# Catch-all - LOWER priority (order: 100)
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: frontend
  annotations:
    alb.ingress.kubernetes.io/group.name: cluster-shared-alb
    alb.ingress.kubernetes.io/group.order: '100'
    external-dns.alpha.kubernetes.io/hostname: "*.example.com"
spec:
  ingressClassName: alb
  rules:
  - host: "*.example.com"
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: frontend
            port:
              number: 80
```

**Result**: 
- `api.example.com/v1` → api-v1 service (priority 10)
- `anything.example.com` → frontend service (priority 100)

## Certificate Management

### Option 1: Wildcard Certificate (Recommended)

**Create wildcard ACM certificate**:
```hcl
resource "aws_acm_certificate" "wildcard" {
  domain_name               = "*.example.com"
  subject_alternative_names = ["example.com"]
  validation_method         = "DNS"
  
  lifecycle {
    create_before_destroy = true
  }
}
```

**Use in all ingresses**:
```yaml
annotations:
  alb.ingress.kubernetes.io/certificate-arn: arn:aws:acm:us-east-1:123456789012:certificate/wildcard-xxxxx
```

### Option 2: Multiple Certificates

**List multiple certificates**:
```yaml
annotations:
  alb.ingress.kubernetes.io/certificate-arn: arn:aws:acm:us-east-1:123456789012:certificate/cert1,arn:aws:acm:us-east-1:123456789012:certificate/cert2
```

ALB will use SNI to select the correct certificate.

## Advanced Configurations

### Internal and External ALBs

**External ALB** (Internet-facing):
```yaml
annotations:
  alb.ingress.kubernetes.io/group.name: external-alb
  alb.ingress.kubernetes.io/scheme: internet-facing
```

**Internal ALB** (Private):
```yaml
annotations:
  alb.ingress.kubernetes.io/group.name: internal-alb
  alb.ingress.kubernetes.io/scheme: internal
```

**Result**: Two ALBs, one public and one private.

### Per-Namespace Grouping

**Production namespace**:
```yaml
annotations:
  alb.ingress.kubernetes.io/group.name: prod-alb
```

**Staging namespace**:
```yaml
annotations:
  alb.ingress.kubernetes.io/group.name: staging-alb
```

**Result**: Separate ALBs per environment.

### WAF Integration

Add WAF to shared ALB:
```yaml
annotations:
  alb.ingress.kubernetes.io/group.name: cluster-shared-alb
  alb.ingress.kubernetes.io/wafv2-acl-arn: arn:aws:wafv2:us-east-1:123456789012:regional/webacl/xxx/xxx
```

Only needs to be set on ONE ingress in the group.

### Custom ALB Name

```yaml
annotations:
  alb.ingress.kubernetes.io/group.name: cluster-shared-alb
  alb.ingress.kubernetes.io/load-balancer-name: my-cluster-alb
```

**Result**: ALB named `my-cluster-alb` instead of auto-generated name.

### Target Group Attributes

```yaml
annotations:
  alb.ingress.kubernetes.io/group.name: cluster-shared-alb
  alb.ingress.kubernetes.io/target-group-attributes: deregistration_delay.timeout_seconds=30,stickiness.enabled=true,stickiness.lb_cookie.duration_seconds=86400
```

## Common Patterns

### Pattern 1: Simple Multi-App

**Use Case**: Multiple apps, all need HTTPS, wildcard cert

```yaml
# Just set group.name and certificate on each
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: <app>
  annotations:
    alb.ingress.kubernetes.io/group.name: cluster-shared-alb
    alb.ingress.kubernetes.io/certificate-arn: arn:aws:acm:us-east-1:123456789012:certificate/wildcard
    external-dns.alpha.kubernetes.io/hostname: <app>.example.com
spec:
  ingressClassName: alb
  rules:
  - host: <app>.example.com
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: <app>
            port:
              number: 80
```

### Pattern 2: API + Frontend

**Use Case**: API backend + Frontend, different health checks

```yaml
---
# API with specific health check
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: api
  annotations:
    alb.ingress.kubernetes.io/group.name: cluster-shared-alb
    alb.ingress.kubernetes.io/group.order: '10'
    alb.ingress.kubernetes.io/healthcheck-path: /api/health
    alb.ingress.kubernetes.io/healthcheck-interval-seconds: '10'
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
# Frontend with different health check
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: frontend
  annotations:
    alb.ingress.kubernetes.io/group.name: cluster-shared-alb
    alb.ingress.kubernetes.io/group.order: '20'
    alb.ingress.kubernetes.io/healthcheck-path: /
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
              number: 3000
```

### Pattern 3: Multi-Tenant SaaS

**Use Case**: Customer subdomains, all on one ALB

```yaml
---
# Customer 1
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: customer1
  annotations:
    alb.ingress.kubernetes.io/group.name: saas-alb
    alb.ingress.kubernetes.io/group.order: '10'
    external-dns.alpha.kubernetes.io/hostname: customer1.saas.example.com
spec:
  ingressClassName: alb
  rules:
  - host: customer1.saas.example.com
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: app
            port:
              number: 80
---
# Customer 2
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: customer2
  annotations:
    alb.ingress.kubernetes.io/group.name: saas-alb
    alb.ingress.kubernetes.io/group.order: '20'
    external-dns.alpha.kubernetes.io/hostname: customer2.saas.example.com
spec:
  ingressClassName: alb
  rules:
  - host: customer2.saas.example.com
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: app
            port:
              number: 80
```

## Cost Analysis

### Scenario: 10 Applications

**Without ALB Grouping**:
- 10 ALBs × $16/month = **$160/month**
- 10 ALBs × data transfer = ~$50/month
- **Total: ~$210/month**

**With ALB Grouping**:
- 1 ALB × $16/month = **$16/month**
- 1 ALB × data transfer = ~$10/month
- **Total: ~$26/month**
- **Savings: $184/month (88%)**

### Monthly Cost Per ALB

- ALB hours: $0.0225/hour × 730 hours = **$16.43/month**
- LCU usage: Variable (depends on traffic)
- Data transfer: Variable (depends on traffic)

## Limitations and Considerations

### Limitations

1. **ALB Listener Limit**: 100 rules per ALB
   - One rule per ingress host/path combination
   - Monitor with: `aws elbv2 describe-rules --listener-arn <arn> --query 'length(Rules)'`

2. **Target Groups**: 1000 target groups per region (shared across all ALBs)

3. **Certificates**: 25 certificates per ALB

4. **Security Groups**: 5 security groups per ALB

### When NOT to Use Grouping

1. **Strict Isolation Required**: Compliance/security needs separate ALBs
2. **Different Regions**: Cannot group across regions
3. **Different VPCs**: Cannot group across VPCs
4. **Performance Critical**: High-traffic apps may benefit from dedicated ALB

## Troubleshooting

### Issue: Multiple ALBs Created Despite group.name

**Check**:
```bash
kubectl get ingress -o yaml | grep -A5 "group.name"
```

**Common Causes**:
- Typo in `group.name` (case-sensitive!)
- Different `scheme` values (internet-facing vs internal)
- Ingresses in different namespaces without explicit grouping

**Solution**: Ensure exact match:
```yaml
alb.ingress.kubernetes.io/group.name: cluster-shared-alb  # Must be identical
```

### Issue: ALB Not Found

**Check ALB Controller logs**:
```bash
kubectl logs -n kube-system deployment/aws-load-balancer-controller
```

**Common Causes**:
- ALB Controller not installed
- IAM permissions missing
- Subnet tags incorrect

### Issue: Some Apps Not Routing Correctly

**Check group.order priority**:
```bash
kubectl get ingress -o yaml | grep -B2 "group.order"
```

**Solution**: Ensure correct priority (lower = higher priority)

## Monitoring

### View ALB Rules

```bash
# Get ALB ARN
ALB_ARN=$(aws elbv2 describe-load-balancers \
  --query 'LoadBalancers[?contains(LoadBalancerName, `k8s-clustershar`)].LoadBalancerArn' \
  --output text)

# Get listener ARN
LISTENER_ARN=$(aws elbv2 describe-listeners \
  --load-balancer-arn $ALB_ARN \
  --query 'Listeners[?Port==`443`].ListenerArn' \
  --output text)

# List all rules
aws elbv2 describe-rules --listener-arn $LISTENER_ARN \
  --query 'Rules[*].[Priority,Conditions[0].Values[0]]' \
  --output table
```

### CloudWatch Metrics

```bash
# Request count per target group
aws cloudwatch get-metric-statistics \
  --namespace AWS/ApplicationELB \
  --metric-name RequestCount \
  --dimensions Name=LoadBalancer,Value=app/k8s-cluster... \
  --start-time $(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%S) \
  --end-time $(date -u +%Y-%m-%dT%H:%M:%S) \
  --period 300 \
  --statistics Sum
```

## Best Practices

1. ✅ **Use One Group Name**: `cluster-shared-alb` for all cluster ingresses
2. ✅ **Set group.order**: Even if not strictly needed, helps with future changes
3. ✅ **Wildcard Certificate**: Use `*.example.com` for all apps
4. ✅ **Consistent Annotations**: Use the same ALB settings across all ingresses
5. ✅ **External DNS**: Automatic DNS records for all ingresses
6. ✅ **Monitor Limits**: Watch rule count (100 max per ALB)
7. ✅ **Document Priorities**: Keep a list of which apps use which order numbers

## References

- [ALB Ingress Controller Annotations](https://kubernetes-sigs.github.io/aws-load-balancer-controller/v2.8/guide/ingress/annotations/)
- [IngressGroup](https://kubernetes-sigs.github.io/aws-load-balancer-controller/v2.8/guide/ingress/ingress_group/)
- [ALB Pricing](https://aws.amazon.com/elasticloadbalancing/pricing/)
- [External DNS Documentation](https://github.com/kubernetes-sigs/external-dns)