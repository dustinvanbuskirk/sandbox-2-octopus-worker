# ArgoCD Integration Guide

This Terraform configuration includes optional ArgoCD installation for GitOps workflows alongside Octopus Deploy workers.

## Table of Contents
- [Overview](#overview)
- [Quick Start](#quick-start)
- [Configuration Options](#configuration-options)
- [Installation Scenarios](#installation-scenarios)
- [Access ArgoCD](#access-argocd)
- [IRSA Configuration](#irsa-configuration)
- [Integration with Octopus Deploy](#integration-with-octopus-deploy)
- [Troubleshooting](#troubleshooting)

## Overview

ArgoCD is a declarative, GitOps continuous delivery tool for Kubernetes. This integration allows you to:

- Deploy ArgoCD alongside Octopus Deploy workers
- Use GitOps workflows for Kubernetes deployments
- Leverage ArgoCD for application deployment while using Octopus for infrastructure
- Optionally configure AWS IRSA for ECR access

## Quick Start

### 1. Enable ArgoCD Installation

In your `terraform.tfvars`:

```hcl
# Basic installation
install_argocd             = true
argocd_server_service_type = "LoadBalancer"
argocd_domain              = "argocd.example.com"
```

### 2. Apply Terraform Configuration

```bash
terraform apply
```

### 3. Get Admin Password

```bash
# Method 1: From Terraform output (sensitive)
terraform output -raw argocd_initial_admin_password

# Method 2: From Kubernetes secret
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d && echo

# Method 3: View connection info file
cat argocd-connection-*.txt
```

### 4. Access ArgoCD

**If using LoadBalancer:**
```bash
# Get LoadBalancer URL
kubectl get svc argocd-server -n argocd -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'

# Access at: https://<loadbalancer-url>
```

**If using ClusterIP:**
```bash
# Port-forward to local machine
kubectl port-forward svc/argocd-server -n argocd 8080:443

# Access at: https://localhost:8080
```

### 5. Login

- **Username:** `admin`
- **Password:** Use the password retrieved in step 3
- **⚠️ IMPORTANT:** Change the password immediately after first login!

## Configuration Options

### Basic Configuration

```hcl
# Enable/disable ArgoCD installation
install_argocd = true

# Helm chart version
argocd_chart_version = "7.7.9"

# Kubernetes namespace
argocd_namespace = "argocd"

# Domain name
argocd_domain = "argocd.example.com"
```

### Service Type Options

```hcl
# Option 1: LoadBalancer (AWS ELB/NLB)
argocd_server_service_type = "LoadBalancer"

# Option 2: ClusterIP (use with port-forward or Ingress)
argocd_server_service_type = "ClusterIP"

# Option 3: NodePort
argocd_server_service_type = "NodePort"
```

### High Availability Configuration

```hcl
# Enable Redis HA
argocd_redis_ha_enabled = true

# Increase replica counts
argocd_controller_replicas     = 2
argocd_server_replicas         = 2
argocd_repo_server_replicas    = 2
argocd_applicationset_replicas = 2
```

### Resource Configuration

```hcl
# Server resources
argocd_server_resources_requests_cpu    = "250m"
argocd_server_resources_requests_memory = "256Mi"
argocd_server_resources_limits_cpu      = "500m"
argocd_server_resources_limits_memory   = "512Mi"
```

### AWS IRSA Configuration

```hcl
# Enable IRSA for ArgoCD
create_argocd_irsa_role  = true
argocd_irsa_role_name    = "argocd-server-role"

# Enable ECR access
argocd_enable_ecr_access = true
```

### Custom Values File

```hcl
# Use custom Helm values
argocd_values_file = "argocd-values.yaml"
```

## Installation Scenarios

### Scenario 1: Development Environment

Simple, single-replica installation with port-forward access:

```hcl
install_argocd             = true
argocd_server_service_type = "ClusterIP"
argocd_domain              = "argocd.local"
argocd_server_insecure     = true
argocd_metrics_enabled     = false
```

Access via: `kubectl port-forward svc/argocd-server -n argocd 8080:443`

### Scenario 2: Production Environment

High-availability installation with LoadBalancer:

```hcl
install_argocd                  = true
argocd_server_service_type      = "LoadBalancer"
argocd_domain                   = "argocd.example.com"
argocd_server_insecure          = false
argocd_redis_ha_enabled         = true
argocd_controller_replicas      = 2
argocd_server_replicas          = 2
argocd_repo_server_replicas     = 2
argocd_applicationset_replicas  = 2
argocd_metrics_enabled          = true
create_argocd_irsa_role         = true
argocd_enable_ecr_access        = true
```

### Scenario 3: AWS ECR Integration

Enable ArgoCD to pull images from AWS ECR:

```hcl
install_argocd           = true
create_argocd_irsa_role  = true
argocd_enable_ecr_access = true
```

The IRSA role will automatically allow ArgoCD to:
- Authenticate with ECR
- Pull container images
- List repositories

### Scenario 4: Custom Configuration

Use a custom values file for advanced configuration:

```hcl
install_argocd     = true
argocd_values_file = "my-argocd-values.yaml"
```

See `argocd-values.yaml.example` for a comprehensive example.

## Access ArgoCD

### Web UI Access

**LoadBalancer:**
```bash
# Get URL
ARGOCD_URL=$(kubectl get svc argocd-server -n argocd -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
echo "ArgoCD URL: https://$ARGOCD_URL"

# Open in browser
open "https://$ARGOCD_URL"
```

**ClusterIP (Port-Forward):**
```bash
# Port-forward
kubectl port-forward svc/argocd-server -n argocd 8080:443

# Open in browser
open "https://localhost:8080"
```

### CLI Access

**Install ArgoCD CLI:**

```bash
# macOS
brew install argocd

# Linux
curl -sSL -o argocd-linux-amd64 https://github.com/argoproj/argo-cd/releases/latest/download/argocd-linux-amd64
sudo install -m 555 argocd-linux-amd64 /usr/local/bin/argocd
rm argocd-linux-amd64

# Windows
choco install argocd-cli
```

**Login via CLI:**

```bash
# Get password
ARGOCD_PASSWORD=$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d)

# Login (LoadBalancer)
argocd login $ARGOCD_URL --username admin --password $ARGOCD_PASSWORD

# Login (Port-forward)
argocd login localhost:8080 --username admin --password $ARGOCD_PASSWORD --insecure
```

### Change Admin Password

**Via UI:**
1. Login to ArgoCD UI
2. Click on "User Info" (top-right)
3. Click "Update Password"
4. Enter current and new password

**Via CLI:**
```bash
argocd account update-password
```

## IRSA Configuration

### What is IRSA?

IRSA (IAM Roles for Service Accounts) allows ArgoCD pods to assume an AWS IAM role without using static credentials.

### Enable IRSA for ArgoCD

```hcl
create_argocd_irsa_role  = true
argocd_irsa_role_name    = "argocd-server-role"
argocd_enable_ecr_access = true
```

### What This Provides

When enabled, ArgoCD can:

1. **Pull from ECR**: Authenticate and pull container images from AWS ECR
2. **AWS API Access**: Make AWS API calls using temporary credentials
3. **No Static Credentials**: No need to store AWS access keys in Kubernetes secrets

### Verify IRSA

```bash
# Check service account annotation
kubectl get sa argocd-server -n argocd -o jsonpath='{.metadata.annotations.eks\.amazonaws\.com/role-arn}'

# Check pod environment variables
kubectl exec -n argocd deployment/argocd-server -- env | grep AWS

# Expected output:
# AWS_ROLE_ARN=arn:aws:iam::ACCOUNT:role/argocd-server-role
# AWS_WEB_IDENTITY_TOKEN_FILE=/var/run/secrets/eks.amazonaws.com/serviceaccount/token
```

### Using ECR Images in ArgoCD

Once IRSA is configured with ECR access, you can reference ECR images directly:

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: my-app
spec:
  source:
    helm:
      parameters:
      - name: image.repository
        value: 123456789012.dkr.ecr.us-east-1.amazonaws.com/my-app
      - name: image.tag
        value: v1.0.0
```

No additional image pull secrets needed!

## Integration with Octopus Deploy

### Complementary Usage

ArgoCD and Octopus Deploy can work together:

- **ArgoCD**: Application deployments, GitOps workflows
- **Octopus Deploy**: Infrastructure provisioning, ECS deployments, multi-environment orchestration

### Example Workflow

1. **Octopus** provisions infrastructure (ECS, RDS, etc.)
2. **ArgoCD** deploys Kubernetes applications
3. **Octopus workers** can trigger ArgoCD syncs or manage ArgoCD Applications

### Triggering ArgoCD from Octopus

You can trigger ArgoCD syncs from Octopus deployment steps:

```bash
# Install ArgoCD CLI in worker if not present
if ! command -v argocd &> /dev/null; then
    curl -sSL -o /tmp/argocd https://github.com/argoproj/argo-cd/releases/latest/download/argocd-linux-amd64
    sudo install -m 555 /tmp/argocd /usr/local/bin/argocd
fi

# Login to ArgoCD
argocd login $ARGOCD_SERVER --username $ARGOCD_USERNAME --password $ARGOCD_PASSWORD --grpc-web

# Sync application
argocd app sync my-application --prune

# Wait for sync to complete
argocd app wait my-application --health
```

### Managing ArgoCD Applications via Octopus

Use Octopus to create/update ArgoCD Applications:

```bash
kubectl apply -f - <<EOF
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: my-app
  namespace: argocd
spec:
  project: default
  source:
    repoURL: https://github.com/my-org/my-repo
    targetRevision: main
    path: k8s/overlays/#{Octopus.Environment.Name}
  destination:
    server: https://kubernetes.default.svc
    namespace: #{Octopus.Environment.Name}
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
EOF
```

## Troubleshooting

### Cannot Access ArgoCD UI

**Check service status:**
```bash
kubectl get svc argocd-server -n argocd
kubectl get pods -n argocd
```

**Check LoadBalancer (if using):**
```bash
kubectl describe svc argocd-server -n argocd
```

**Common issues:**
- LoadBalancer provisioning can take 2-3 minutes
- Check security groups allow ingress on ports 80/443
- Verify DNS points to LoadBalancer if using custom domain

### Password Not Working

**Reset admin password:**
```bash
# Generate new password
kubectl -n argocd patch secret argocd-secret \
  -p '{"stringData": {"admin.password": "'$(htpasswd -bnBC 10 "" 'newpassword' | tr -d ':\n')'"}}'

# Restart ArgoCD server
kubectl rollout restart deployment argocd-server -n argocd
```

### Pods Not Starting

**Check pod status:**
```bash
kubectl get pods -n argocd
kubectl describe pod <pod-name> -n argocd
kubectl logs <pod-name> -n argocd
```

**Common issues:**
- Insufficient resources (check EKS Auto Mode provisioning)
- Image pull errors (check IRSA/ECR permissions)
- Configuration errors (check Helm values)

### IRSA Not Working

**Verify OIDC provider:**
```bash
aws iam list-open-id-connect-providers
```

**Check service account annotation:**
```bash
kubectl get sa argocd-server -n argocd -o yaml
```

**Check pod environment:**
```bash
POD=$(kubectl get pod -n argocd -l app.kubernetes.io/name=argocd-server -o jsonpath='{.items[0].metadata.name}')
kubectl exec -n argocd $POD -- env | grep AWS
```

**Test AWS credentials:**
```bash
kubectl exec -n argocd $POD -- aws sts get-caller-identity
```

### Applications Not Syncing

**Check application status:**
```bash
argocd app get my-application
```

**View sync errors:**
```bash
argocd app get my-application --show-operation
```

**Force sync:**
```bash
argocd app sync my-application --force
```

### ECR Pull Errors

**Verify IRSA is configured:**
```bash
# Check role ARN
terraform output argocd_irsa_role_arn

# Verify ECR permissions
aws iam get-role-policy --role-name argocd-server-role --policy-name ArgoCDECRReadAccess
```

**Test ECR access from pod:**
```bash
kubectl exec -n argocd deployment/argocd-server -- \
  aws ecr get-login-password --region us-east-1 | head -c 50
```

## Additional Resources

- [ArgoCD Documentation](https://argo-cd.readthedocs.io/)
- [ArgoCD Best Practices](https://argo-cd.readthedocs.io/en/stable/user-guide/best_practices/)
- [ArgoCD Helm Chart](https://github.com/argoproj/argo-helm/tree/main/charts/argo-cd)
- [Octopus Deploy Documentation](https://octopus.com/docs)

## Terraform Outputs

After installation, use these outputs:

```bash
# View all ArgoCD outputs
terraform output | grep argocd

# Get specific values
terraform output argocd_initial_admin_password
terraform output argocd_get_password_command
terraform output argocd_port_forward_command
terraform output argocd_configuration
```

## Security Best Practices

1. **Change Default Password**: Immediately change admin password after installation
2. **Enable TLS**: Use proper TLS certificates in production (not insecure mode)
3. **Configure RBAC**: Set up proper role-based access control
4. **Enable SSO**: Use SSO (GitHub, Okta, etc.) for user authentication
5. **Review Policies**: Configure AppProjects and RBAC policies
6. **Enable Audit**: Enable audit logging for compliance
7. **Network Policies**: Apply Kubernetes network policies
8. **Secrets Management**: Use sealed secrets or external secrets operators

## Next Steps

After installing ArgoCD:

1. Change the default admin password
2. Configure Git repositories
3. Create your first Application
4. Set up RBAC and users
5. Configure notifications (Slack, email, etc.)
6. Set up SSO if needed
7. Configure AppProjects for multi-tenancy
8. Enable metrics and monitoring