# Octopus ArgoCD Gateway Integration Guide

This Terraform configuration includes optional installation of the Octopus ArgoCD Gateway, which enables seamless integration between Octopus Deploy and ArgoCD.

## Table of Contents
- [Overview](#overview)
- [Architecture](#architecture)
- [Quick Start](#quick-start)
- [Configuration Options](#configuration-options)
- [Installation Scenarios](#installation-scenarios)
- [Setting Up in Octopus Deploy](#setting-up-in-octopus-deploy)
- [Usage Examples](#usage-examples)
- [Troubleshooting](#troubleshooting)

## Overview

The Octopus ArgoCD Gateway is a bridge service that enables Octopus Deploy to:
- Sync ArgoCD applications as part of deployment processes
- Monitor ArgoCD application health
- Trigger ArgoCD operations from Octopus workflows
- Use Octopus variables and environments with ArgoCD applications

### Key Benefits

- **Unified Deployment Platform**: Manage both traditional and GitOps deployments from Octopus
- **Environment Promotion**: Use Octopus's environment promotion with ArgoCD applications
- **Approval Workflows**: Leverage Octopus approval gates for ArgoCD syncs
- **Visibility**: Monitor ArgoCD deployments alongside other deployments in Octopus
- **Variables & Secrets**: Use Octopus variable management with ArgoCD

## Architecture

```
┌────────────────────────────────────────────────────────┐
│                    Octopus Deploy                      │
│                                                        |
│  ┌──────────────────────────────────────────────────┐  │
│  │         Deployment Process                       │  │
│  |                                                  |  |
│  │  1. Provision Infrastructure                     │  │
│  │  2. Sync ArgoCD Application ────────┐            │  │
│  │  3. Health Check                    │            │  │
│  │  4. Approval Gate                   │            │  │
│  └─────────────────────────────────────┼────────────┘  │
└────────────────────────────────────────┼───────────────┘
                                         │
                                         │ API Calls
                                         ▼
          ┌──────────────────────────────────────────┐
          │    Octopus ArgoCD Gateway (EKS)          │
          │                                          │
          │  - Translates Octopus API calls          │
          │  - Manages ArgoCD authentication         │
          │  - Provides health status                │
          └──────────────────────────────────────────┘
                         │              │
                         │              │
            ┌────────────┘              └────────────┐
            │                                        │
            ▼                                        ▼
  ┌──────────────────┐                    ┌──────────────────┐
  │     ArgoCD       │                    │   Kubernetes     │
  │     Server       │◄───────────────────│    Cluster       │
  │                  │   Monitors/Syncs   │                  │
  └──────────────────┘                    └──────────────────┘
            │
            │ Pulls manifests
            ▼
  ┌──────────────────┐
  │   Git Repository │
  │   (Manifests)    │
  └──────────────────┘
```

## Quick Start

### Prerequisites

- Octopus Deploy instance (Cloud or self-hosted)
- ArgoCD installed (either by this Terraform config or existing)
- EKS cluster (created or existing)

### 1. Enable Gateway Installation

**With Auto-Configured ArgoCD (Recommended):**

```hcl
# terraform.tfvars

# Install both ArgoCD and Gateway
install_argocd                 = true
install_octopus_argocd_gateway = true
gateway_service_type           = "LoadBalancer"
```

**With Existing ArgoCD:**

```hcl
# terraform.tfvars

# Install Gateway only, connect to existing ArgoCD
install_octopus_argocd_gateway = true
gateway_argocd_server_url      = "https://argocd.example.com"
gateway_argocd_username        = "admin"
gateway_argocd_password        = "your-argocd-password"
gateway_service_type           = "LoadBalancer"
```

### 2. Apply Terraform Configuration

```bash
terraform apply
```

### 3. Get Gateway URL

```bash
# For LoadBalancer service type
kubectl get svc octopus-argocd-gateway -n octopus-argocd-gateway

# Or use Terraform output
terraform output gateway_octopus_setup_instructions
```

### 4. Configure in Octopus Deploy

See [Setting Up in Octopus Deploy](#setting-up-in-octopus-deploy) section below.

## Configuration Options

### Basic Configuration

```hcl
# Enable Gateway installation
install_octopus_argocd_gateway = true

# Helm chart version
gateway_chart_version = "1.*.*"

# Kubernetes namespace
gateway_namespace = "octopus-argocd-gateway"
```

### Gateway Service Configuration

```hcl
# Gateway URL (used for webhooks and callbacks)
gateway_url = "http://octopus-argocd-gateway.octopus-argocd-gateway.svc.cluster.local"

# Gateway port
gateway_port = 8080

# Service type
gateway_service_type = "LoadBalancer"  # or ClusterIP, NodePort

# Service port
gateway_service_port = 8080
```

### ArgoCD Connection (Auto or Manual)

**Auto-Configuration (when ArgoCD installed by Terraform):**
```hcl
install_argocd = true
install_octopus_argocd_gateway = true

# These are auto-configured:
# - gateway_argocd_server_url
# - gateway_argocd_password
```

**Manual Configuration (existing ArgoCD):**
```hcl
install_argocd = false
install_octopus_argocd_gateway = true

gateway_argocd_server_url = "https://argocd.example.com"
gateway_argocd_username   = "admin"
gateway_argocd_password   = "your-password"
```

### Scaling Configuration

```hcl
# Number of Gateway replicas
gateway_replica_count = 2

# Resource limits
gateway_resources_requests_cpu    = "100m"
gateway_resources_requests_memory = "128Mi"
gateway_resources_limits_cpu      = "500m"
gateway_resources_limits_memory   = "512Mi"
```

### IRSA Configuration (Optional)

```hcl
# Enable IAM role for Gateway service account
create_gateway_irsa_role = true
gateway_irsa_role_name   = "octopus-argocd-gateway-role"

# Optional: Custom IAM policy
gateway_irsa_policy_json = jsonencode({
  Version = "2012-10-17"
  Statement = [{
    Effect   = "Allow"
    Action   = ["s3:GetObject"]
    Resource = ["arn:aws:s3:::my-bucket/*"]
  }]
})
```

## Installation Scenarios

### Scenario 1: Complete Setup (ArgoCD + Gateway)

Install both ArgoCD and Gateway together with auto-configuration:

```hcl
# ArgoCD installation
install_argocd             = true
argocd_server_service_type = "LoadBalancer"
argocd_domain              = "argocd.example.com"

# Gateway installation (auto-configured)
install_octopus_argocd_gateway = true
gateway_service_type           = "LoadBalancer"
```

**Benefits:**
- Fully automated configuration
- ArgoCD credentials auto-detected
- Single Terraform apply for both services

### Scenario 2: Gateway with Existing ArgoCD

Connect Gateway to an existing ArgoCD installation:

```hcl
install_argocd                 = false
install_octopus_argocd_gateway = true

gateway_argocd_server_url = "https://argocd.company.com"
gateway_argocd_username   = "admin"
gateway_argocd_password   = "existing-password"
gateway_service_type      = "LoadBalancer"
```

**Use Case:**
- ArgoCD managed separately
- Existing ArgoCD in different cluster
- ArgoCD managed by another team

### Scenario 3: Internal Gateway (ClusterIP)

Gateway accessible only from within cluster:

```hcl
install_octopus_argocd_gateway = true
gateway_service_type           = "ClusterIP"
```

**Use Case:**
- Gateway accessed through Ingress controller
- Internal-only deployments
- Cost optimization (no LoadBalancer)

**Access via Port-Forward:**
```bash
kubectl port-forward svc/octopus-argocd-gateway -n octopus-argocd-gateway 8080:8080
```

### Scenario 4: High-Availability Gateway

Production-ready HA configuration:

```hcl
# HA ArgoCD
install_argocd              = true
argocd_redis_ha_enabled     = true
argocd_controller_replicas  = 2
argocd_server_replicas      = 2
argocd_repo_server_replicas = 2

# HA Gateway
install_octopus_argocd_gateway = true
gateway_replica_count          = 3
gateway_service_type           = "LoadBalancer"
create_gateway_irsa_role       = true
```

**Features:**
- Multiple replicas for both services
- Redis HA for ArgoCD
- IRSA for AWS integrations
- Production-ready setup

### Scenario 5: Gateway Only (Minimal)

Install just the Gateway to connect to existing ArgoCD:

```hcl
install_octopus_argocd_gateway = true
gateway_argocd_server_url      = "https://argocd.example.com"
gateway_argocd_username        = "admin"
gateway_argocd_password        = "password"
gateway_service_type           = "NodePort"
gateway_replica_count          = 1
```

## Setting Up in Octopus Deploy

### 1. Get Gateway URL

```bash
# For LoadBalancer
GATEWAY_URL=$(kubectl get svc octopus-argocd-gateway -n octopus-argocd-gateway -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
echo "Gateway URL: http://$GATEWAY_URL:8080"

# Or view in outputs
terraform output gateway_octopus_setup_instructions
```

### 2. Add ArgoCD Target in Octopus

1. **Navigate to Infrastructure:**
   - Go to `Infrastructure` → `Deployment Targets`

2. **Add New Target:**
   - Click `Add Deployment Target`
   - Select `ArgoCD` as the target type

3. **Configure Target:**
   ```
   Display Name: ArgoCD Cluster (EKS)
   Gateway URL: http://<gateway-url>:8080
   
   ArgoCD Details:
   - Server URL: https://argocd-server.argocd.svc.cluster.local
   - Username: admin
   - Password: [ArgoCD admin password]
   
   Environments: [Select appropriate environments]
   Roles: [Add relevant roles, e.g., argocd, kubernetes]
   ```

4. **Test Connection:**
   - Click `Check Health`
   - Verify connection succeeds

5. **Save Target**

### 3. Create ArgoCD Application Deployment

Create a deployment process in Octopus:

**Step 1: Sync ArgoCD Application**
```yaml
Step Type: Run a Script
Script:
  # Sync ArgoCD application via Gateway
  curl -X POST "http://${GatewayURL}:8080/api/applications/sync" \
    -H "Content-Type: application/json" \
    -d '{
      "application": "#{AppName}",
      "revision": "#{GitRevision}",
      "prune": true,
      "dryRun": false
    }'
```

**Step 2: Wait for Sync**
```yaml
Step Type: Run a Script
Script:
  # Poll for sync completion
  until [ "$(curl -s http://${GatewayURL}:8080/api/applications/#{AppName}/health | jq -r '.status')" = "Healthy" ]; do
    echo "Waiting for application to be healthy..."
    sleep 10
  done
  echo "Application is healthy!"
```

**Step 3: Health Check**
```yaml
Step Type: Health Check
Target: ArgoCD Cluster (EKS)
```

## Usage Examples

### Example 1: Simple Application Sync

Create a deployment step that syncs an ArgoCD application:

```bash
#!/bin/bash
# Octopus variables:
# - GatewayURL: Deployment target's gateway URL
# - AppName: Application name in ArgoCD
# - Environment: Current Octopus environment

curl -X POST "${GatewayURL}/api/applications/sync" \
  -H "Content-Type: application/json" \
  -d "{
    \"application\": \"${AppName}\",
    \"revision\": \"main\",
    \"prune\": true
  }"
```

### Example 2: Environment-Specific Sync

Sync different Git branches based on Octopus environment:

```bash
#!/bin/bash
# Map Octopus environments to Git branches
case "${Octopus.Environment.Name}" in
  "Development")
    BRANCH="develop"
    ;;
  "Staging")
    BRANCH="staging"
    ;;
  "Production")
    BRANCH="main"
    ;;
esac

curl -X POST "${GatewayURL}/api/applications/sync" \
  -H "Content-Type: application/json" \
  -d "{
    \"application\": \"${AppName}\",
    \"revision\": \"${BRANCH}\",
    \"prune\": true
  }"
```

### Example 3: Create ArgoCD Application

Create a new ArgoCD application from Octopus:

```bash
#!/bin/bash
kubectl apply -f - <<EOF
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: ${AppName}
  namespace: argocd
spec:
  project: default
  source:
    repoURL: ${GitRepo}
    targetRevision: ${GitBranch}
    path: k8s/overlays/${Octopus.Environment.Name}
  destination:
    server: https://kubernetes.default.svc
    namespace: ${TargetNamespace}
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
    syncOptions:
      - CreateNamespace=true
EOF
```

### Example 4: Rollback ArgoCD Application

Rollback to a previous revision:

```bash
#!/bin/bash
# Get previous successful revision
PREV_REVISION=$(curl -s "${GatewayURL}/api/applications/${AppName}/history" | \
  jq -r '.history[] | select(.status == "Synced") | .revision' | \
  head -2 | tail -1)

# Sync to previous revision
curl -X POST "${GatewayURL}/api/applications/sync" \
  -H "Content-Type: application/json" \
  -d "{
    \"application\": \"${AppName}\",
    \"revision\": \"${PREV_REVISION}\",
    \"prune\": true
  }"
```

### Example 5: Multi-Application Deployment

Deploy multiple related applications:

```bash
#!/bin/bash
APPLICATIONS=("frontend" "backend" "database")

for APP in "${APPLICATIONS[@]}"; do
  echo "Syncing ${APP}..."
  
  curl -X POST "${GatewayURL}/api/applications/sync" \
    -H "Content-Type: application/json" \
    -d "{
      \"application\": \"${APP}-${Octopus.Environment.Name}\",
      \"revision\": \"${GitRevision}\",
      \"prune\": true
    }"
  
  # Wait for sync
  while [ "$(curl -s ${GatewayURL}/api/applications/${APP}-${Octopus.Environment.Name}/health | jq -r '.status')" != "Healthy" ]; do
    echo "Waiting for ${APP} to be healthy..."
    sleep 5
  done
  
  echo "${APP} is healthy!"
done

echo "All applications deployed successfully!"
```

## Troubleshooting

### Gateway Pods Not Starting

**Check pod status:**
```bash
kubectl get pods -n octopus-argocd-gateway
kubectl describe pod <pod-name> -n octopus-argocd-gateway
```

**View logs:**
```bash
kubectl logs -n octopus-argocd-gateway -l app.kubernetes.io/name=octopus-argocd-gateway
```

**Common Issues:**
- Invalid ArgoCD credentials
- ArgoCD server unreachable
- Missing Octopus API key
- Resource constraints

### Cannot Connect to Gateway from Octopus

**For LoadBalancer:**
```bash
# Verify LoadBalancer is provisioned
kubectl get svc octopus-argocd-gateway -n octopus-argocd-gateway

# Check security groups allow traffic
# - Port 8080 must be accessible from Octopus server
```

**For ClusterIP:**
```bash
# Verify you're using the correct internal URL
# Gateway only accessible from within cluster
```

**Test connectivity:**
```bash
# From Octopus server or any external machine
curl http://<gateway-url>:8080/health

# Expected response: {"status": "healthy"}
```

### ArgoCD Authentication Failures

**Check credentials:**
```bash
# View credentials stored in secret
kubectl get secret argocd-credentials -n octopus-argocd-gateway -o jsonpath='{.data.password}' | base64 -d

# Verify these match ArgoCD admin password
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d
```

**Test ArgoCD connection from Gateway pod:**
```bash
POD=$(kubectl get pod -n octopus-argocd-gateway -l app.kubernetes.io/name=octopus-argocd-gateway -o jsonpath='{.items[0].metadata.name}')

kubectl exec -n octopus-argocd-gateway $POD -- \
  curl -k https://argocd-server.argocd.svc.cluster.local
```

### Gateway Returns 500 Errors

**Check Gateway logs:**
```bash
kubectl logs -n octopus-argocd-gateway -l app.kubernetes.io/name=octopus-argocd-gateway --tail=100
```

**Common causes:**
- ArgoCD server unreachable
- Invalid application name
- Permission issues in ArgoCD
- Network policies blocking traffic

### Application Sync Fails

**Check ArgoCD application status:**
```bash
# Using ArgoCD CLI
argocd app get <app-name>

# Using kubectl
kubectl get application <app-name> -n argocd -o yaml
```

**View sync errors:**
```bash
argocd app get <app-name> --show-operation
```

**Common issues:**
- Invalid Git repository URL
- Authentication issues with Git
- Invalid Kubernetes manifests
- Insufficient RBAC permissions

### Performance Issues

**Check resource usage:**
```bash
kubectl top pods -n octopus-argocd-gateway
```

**Increase resources if needed:**
```hcl
gateway_resources_requests_cpu    = "250m"
gateway_resources_requests_memory = "256Mi"
gateway_resources_limits_cpu      = "1000m"
gateway_resources_limits_memory   = "1Gi"
```

**Scale replicas:**
```hcl
gateway_replica_count = 3
```

## Gateway API Reference

### Health Endpoint

```bash
GET /health

Response:
{
  "status": "healthy",
  "argocd": "connected",
  "octopus": "connected"
}
```

### Sync Application

```bash
POST /api/applications/sync

Body:
{
  "application": "my-app",
  "revision": "main",
  "prune": true,
  "dryRun": false
}

Response:
{
  "status": "success",
  "revision": "abc123",
  "syncStartedAt": "2024-01-15T10:30:00Z"
}
```

### Get Application Health

```bash
GET /api/applications/{name}/health

Response:
{
  "status": "Healthy",
  "message": "All resources are healthy",
  "resources": [...]
}
```

### List Applications

```bash
GET /api/applications

Response:
{
  "applications": [
    {
      "name": "my-app",
      "status": "Healthy",
      "syncStatus": "Synced"
    }
  ]
}
```

## Security Best Practices

1. **Use HTTPS**: Configure TLS for Gateway in production
2. **Rotate Credentials**: Regularly rotate ArgoCD admin password
3. **Network Policies**: Restrict Gateway network access
4. **RBAC**: Use least-privilege ArgoCD service accounts
5. **Audit Logs**: Monitor Gateway and ArgoCD logs
6. **Secrets Management**: Consider using external secrets operators

## Additional Resources

- [Octopus ArgoCD Gateway Repository](https://github.com/OctopusDeploy/octopus-argocd-gateway)
- [Octopus Deploy ArgoCD Documentation](https://octopus.com/docs/deployments/kubernetes/argocd)
- [ArgoCD Documentation](https://argo-cd.readthedocs.io/)
- [Octopus Deploy Documentation](https://octopus.com/docs)

## Next Steps

After setting up the Gateway:

1. Configure the ArgoCD target in Octopus Deploy
2. Create your first GitOps deployment process
3. Set up approval workflows for production syncs
4. Configure notifications for sync events
5. Integrate with your existing CI/CD pipelines
6. Set up monitoring and alerting

## Support

For issues with:
- **Gateway**: https://github.com/OctopusDeploy/octopus-argocd-gateway/issues
- **Octopus Deploy**: https://help.octopus.com
- **ArgoCD**: https://github.com/argoproj/argo-cd/issues