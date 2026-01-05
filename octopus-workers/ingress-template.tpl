# Kubernetes Ingress Template for ${cluster_name}
# This template shows how to create ingresses using the shared ALB configuration
#
# Cluster Domain: ${cluster_fqdn}
# Wildcard Domain: ${wildcard_domain}
# Certificate ARN: ${certificate_arn}
# ALB Group Name: ${alb_group_name}
# ALB Scheme: ${alb_scheme}
# External DNS: ${external_dns_enabled ? "Enabled" : "Disabled"}
#
# Replace the following in your ingress:
# - <APP_NAME>: Your application name
# - <NAMESPACE>: Kubernetes namespace
# - <SERVICE_NAME>: Name of your Kubernetes service
# - <ORDER>: Priority (10, 20, 30, etc. - lower = higher priority)

---
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: <APP_NAME>
  namespace: <NAMESPACE>
  annotations:
    # ============================================
    # Shared ALB Configuration
    # ============================================
    alb.ingress.kubernetes.io/group.name: ${alb_group_name}
    alb.ingress.kubernetes.io/group.order: "<ORDER>"
    
    # ALB Settings
    alb.ingress.kubernetes.io/scheme: ${alb_scheme}
    alb.ingress.kubernetes.io/target-type: ip
    alb.ingress.kubernetes.io/backend-protocol: HTTP
    
    # SSL/TLS Configuration
    alb.ingress.kubernetes.io/certificate-arn: ${certificate_arn}
    alb.ingress.kubernetes.io/listen-ports: '[{"HTTPS":443}, {"HTTP":80}]'
    alb.ingress.kubernetes.io/ssl-redirect: '443'
    
    # Health Check
    alb.ingress.kubernetes.io/healthcheck-path: /
    alb.ingress.kubernetes.io/healthcheck-protocol: HTTP
    alb.ingress.kubernetes.io/healthcheck-interval-seconds: '15'
    alb.ingress.kubernetes.io/healthcheck-timeout-seconds: '5'
    alb.ingress.kubernetes.io/success-codes: '200'
    
%{ if external_dns_enabled ~}
    # ============================================
    # External DNS Configuration
    # ============================================
    external-dns.alpha.kubernetes.io/hostname: <APP_NAME>.${cluster_fqdn}
    # external-dns.alpha.kubernetes.io/ttl: "60"  # Optional: Custom TTL
%{ else ~}
    # External DNS is not enabled
    # You must manually create Route53 record for <APP_NAME>.${cluster_fqdn}
%{ endif ~}
    
    # ============================================
    # Optional: Only set these on FIRST ingress in group
    # ============================================
%{ if alb_name != "" ~}
    # alb.ingress.kubernetes.io/load-balancer-name: ${alb_name}
%{ endif ~}
%{ if alb_tags != "" ~}
    # alb.ingress.kubernetes.io/tags: ${alb_tags}
%{ endif ~}

  labels:
    app: <APP_NAME>

spec:
  ingressClassName: alb
  
  rules:
  - host: <APP_NAME>.${cluster_fqdn}
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: <SERVICE_NAME>
            port:
              number: 80

---
# Example: Vote Application
# ─────────────────────────────────────────────────────────────

apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: vote
  namespace: voting-app
  annotations:
    alb.ingress.kubernetes.io/group.name: ${alb_group_name}
    alb.ingress.kubernetes.io/group.order: "10"
    alb.ingress.kubernetes.io/scheme: ${alb_scheme}
    alb.ingress.kubernetes.io/target-type: ip
    alb.ingress.kubernetes.io/certificate-arn: ${certificate_arn}
    alb.ingress.kubernetes.io/listen-ports: '[{"HTTPS":443}, {"HTTP":80}]'
    alb.ingress.kubernetes.io/ssl-redirect: '443'
    alb.ingress.kubernetes.io/healthcheck-path: /
%{ if external_dns_enabled ~}
    external-dns.alpha.kubernetes.io/hostname: vote.${cluster_fqdn}
%{ endif ~}
spec:
  ingressClassName: alb
  rules:
  - host: vote.${cluster_fqdn}
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: vote
            port:
              number: 80

---
# Example: Result Application
# ─────────────────────────────────────────────────────────────

apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: result
  namespace: voting-app
  annotations:
    alb.ingress.kubernetes.io/group.name: ${alb_group_name}
    alb.ingress.kubernetes.io/group.order: "20"
    alb.ingress.kubernetes.io/scheme: ${alb_scheme}
    alb.ingress.kubernetes.io/target-type: ip
    alb.ingress.kubernetes.io/certificate-arn: ${certificate_arn}
    alb.ingress.kubernetes.io/listen-ports: '[{"HTTPS":443}, {"HTTP":80}]'
    alb.ingress.kubernetes.io/ssl-redirect: '443'
%{ if external_dns_enabled ~}
    external-dns.alpha.kubernetes.io/hostname: result.${cluster_fqdn}
%{ endif ~}
spec:
  ingressClassName: alb
  rules:
  - host: result.${cluster_fqdn}
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: result
            port:
              number: 80

---
# Verification Commands
# ─────────────────────────────────────────────────────────────

# Apply the ingress
# kubectl apply -f <this-file>.yaml

# Check ingress status
# kubectl get ingress -n <NAMESPACE>

# Verify shared ALB group
# kubectl get ingress -A -o custom-columns=NAME:.metadata.name,GROUP:.metadata.annotations.alb\\.ingress\\.kubernetes\\.io/group\\.name,ORDER:.metadata.annotations.alb\\.ingress\\.kubernetes\\.io/group\\.order

# Check ALB creation (should see only ONE)
# aws elbv2 describe-load-balancers --query 'LoadBalancers[?contains(LoadBalancerName, `${alb_group_name}`)].{Name:LoadBalancerName,DNS:DNSName}'

%{ if external_dns_enabled ~}
# Watch External DNS create records
# kubectl logs -n external-dns -l app.kubernetes.io/name=external-dns --follow

# Verify DNS record
# nslookup <APP_NAME>.${cluster_fqdn}
%{ endif ~}

# Test HTTPS
# curl -I https://<APP_NAME>.${cluster_fqdn}