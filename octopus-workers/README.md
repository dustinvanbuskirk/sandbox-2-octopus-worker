# Octopus Deploy EKS Auto Mode Workers

This Terraform configuration deploys Octopus Deploy workers on AWS EKS Auto Mode with optional shared NFS storage, ArgoCD integration, ECR repositories, External DNS, Argo Rollouts, and a Kubernetes deployment target agent.

## Features

- ✅ **EKS Auto Mode** - Fully managed, serverless Kubernetes cluster
- ✅ **Octopus Workers** - Kubernetes-based workers with OIDC authentication
- ✅ **NFS Storage** - Optional shared persistent storage using AWS EFS or existing NFS
- ✅ **IRSA Support** - IAM Roles for Service Accounts for secure AWS access
- ✅ **Domain & Certificate Management** - Centralized wildcard ACM certificate and shared ALB for all cluster ingresses
- ✅ **ArgoCD Integration** - Optional GitOps deployment tool with ALB ingress
- ✅ **Octopus ArgoCD Gateway** - Bridge service for Octopus–ArgoCD integration
- ✅ **External DNS** - Automatic Route53 DNS record management
- ✅ **ECR Repositories** - Per-service container image repositories with lifecycle policies
- ✅ **Argo Rollouts** - Optional progressive delivery (canary, blue-green)
- ✅ **Octopus Agent** - Optional Kubernetes deployment target with cluster monitoring
- ✅ **Flexible Configuration** - Use existing or create new clusters, storage, and worker pools
- ✅ **Production Ready** - High availability, monitoring, and security best practices

## Table of Contents

- [Architecture](#architecture)
- [Prerequisites](#prerequisites)
- [Quick Start](#quick-start)
- [Configuration](#configuration)
- [Domain & Certificate Management](#domain--certificate-management)
- [ArgoCD Integration](#argocd-integration)
- [Octopus ArgoCD Gateway](#octopus-argocd-gateway)
- [External DNS](#external-dns)
- [ECR Repositories](#ecr-repositories)
- [Argo Rollouts](#argo-rollouts)
- [Octopus Agent](#octopus-agent)
- [Outputs](#outputs)
- [Verification](#verification)
- [Troubleshooting](#troubleshooting)
- [File Structure](#file-structure)
- [Clean Up](#clean-up)

## Architecture

```
┌────────────────────────────────────────────────────────────────┐
│                           AWS Cloud                            │
│                                                                │
│  ┌──────────────────────────────────────────────────────────┐  │
│  │                EKS Auto Mode Cluster                     │  │
│  │                                                          │  │
│  │  ┌─────────────┐  ┌──────────┐  ┌──────────────────┐     │  │
│  │  │   Octopus   │  │  ArgoCD  │  │  Octopus Agent   │     │  │
│  │  │   Workers   │  │ (GitOps) │  │  (Deploy Target) │     │  │
│  │  └─────────────┘  └──────────┘  └──────────────────┘     │  │
│  │                                                          │  │
│  │  ┌─────────────┐  ┌──────────┐  ┌──────────────────┐     │  │
│  │  │   ArgoCD    │  │  Argo    │  │   External DNS   │     │  │
│  │  │   Gateway   │  │ Rollouts │  │  (Route53 mgmt)  │     │  │
│  │  └─────────────┘  └──────────┘  └──────────────────┘     │  │
│  │                                                          │  │
│  │  ┌──────────────────────────────────────────────────┐    │  │
│  │  │   NFS CSI Driver + Shared ALB (all ingresses)    │    │  │
│  │  └──────────────────────────────────────────────────┘    │  │
│  └──────────────────────────────────────────────────────────┘  │
│                                                                │
│  ┌─────────────────┐  ┌────────────────┐  ┌─────────────────┐  │
│  │   AWS EFS       │  │  ECR Repos     │  │    Route53      │  │
│  │  (NFS Storage)  │  │ (per service). │  │  (DNS + Cert)   │  │
│  └─────────────────┘  └────────────────┘  └─────────────────┘  │
│                                                                │
│  ┌──────────────────────────────────────────────────────────┐  │
│  │         IAM OIDC Providers (EKS + Octopus)               │  │
│  └──────────────────────────────────────────────────────────┘  │
└────────────────────────────────────────────────────────────────┘
                           │
                           │ Polling Connection
                           ▼
                  ┌─────────────────┐
                  │ Octopus Deploy  │
                  │     Server      │
                  └─────────────────┘
```

## Prerequisites

### Required Tools

- **Terraform** >= 1.0
- **AWS CLI** >= 2.x
- **kubectl** >= 1.29
- **helm** installed
- **Octopus Deploy** instance (Cloud or self-hosted)

### AWS Requirements

- AWS Account with appropriate permissions
- VPC with at least 2 subnets in different AZs
- AWS credentials configured (`aws configure`)
- Subnets tagged for ALB auto-discovery:
  - Internet-facing: `kubernetes.io/role/elb=1`
  - Internal: `kubernetes.io/role/internal-elb=1`

### Octopus Deploy Requirements

- Octopus Deploy API key
- Space configured in Octopus
- Existing ECS deployment role (trust policy will need both OIDC providers)

## Quick Start

### 1. Clone and Configure

```bash
cp terraform.tfvars.example terraform.tfvars
vim terraform.tfvars
```

### 2. Minimum Required Configuration

```hcl
# terraform.tfvars
aws_region     = "us-east-1"
aws_account_id = "123456789012"

vpc_id     = "vpc-xxxxx"
subnet_ids = ["subnet-xxxxx", "subnet-yyyyy", "subnet-zzzzz"]

octopus_server_url  = "https://your-instance.octopus.app"
octopus_polling_url = "https://polling.your-instance.octopus.app"
octopus_api_key     = "API-XXXXXXXXXXXXXXXX"
octopus_space_name  = "Default"

oidc_role_arn = "arn:aws:iam::123456789012:role/ecsCodeDeployRole"
```

### 3. Deploy

```bash
terraform init
terraform plan
terraform apply
```

### 4. Update ECS Deployment Role Trust Policy (Required)

```bash
terraform output -raw complete_trust_policy_example | jq .
# Apply this output to your ECS deployment role in AWS IAM
```

### 5. Verify

```bash
export KUBECONFIG=$(terraform output -raw kubeconfig_path)
kubectl get pods -n octopus-workers
```

## Configuration

### EKS Cluster

```hcl
# Create new cluster (default)
create_eks_cluster  = true
eks_cluster_name    = "octopus-workers"
eks_cluster_version = "1.31"

# Use existing cluster
create_eks_cluster = false
eks_cluster_name   = "my-existing-cluster"
```

### NFS Storage

```hcl
# Automatic EFS creation (recommended)
install_nfs_csi_driver = true
create_efs             = true
efs_throughput_mode    = "elastic"

# Use existing NFS server
install_nfs_csi_driver = true
create_efs             = false
nfs_server             = "fs-xxxxxxxxxxxxxxxxx.efs.us-east-1.amazonaws.com"
nfs_share_path         = "/"
```

### Worker Pool

```hcl
create_worker_pool       = true
octopus_worker_pool_name = "EKS Auto Mode Workers"
octopus_worker_count     = 2
```

For full configuration options, see `terraform.tfvars.example`.

## Domain & Certificate Management

A centralized wildcard ACM certificate and shared ALB serve as the foundation for **all** ingresses in the cluster. This means one certificate and one ALB covers ArgoCD, your applications, and any other services — reducing costs significantly.

```hcl
# Creates: {cluster_name}.example.com + *.{cluster_name}.example.com
base_domain                = "example.com"
create_cluster_certificate = true

# Optional: use a custom subdomain instead of cluster name
# cluster_subdomain = "dev"   # → dev.example.com
# cluster_subdomain = "prod"  # → prod.example.com

# Optional: fully custom domain
# cluster_domain_name = "voting-app.example.com"
```

After `terraform apply`, retrieve the shared configuration for use in Helm deployments:

```bash
# Get shared values file for all Helm deployments
terraform output -raw helm_shared_alb_values > shared-alb-values.yaml

# Quick reference
terraform output cluster_domain           # e.g. octopus-workers.example.com
terraform output cluster_certificate_arn  # Use this in all ingress manifests
terraform output shared_alb_group_name    # Use this in all ingress manifests
```

**📖 See [README-DOMAIN-CERTIFICATE.md](README-DOMAIN-CERTIFICATE.md) for full details.**

## ArgoCD Integration

ArgoCD is installed alongside workers for GitOps workflows. When `argocd_create_ingress = true`, it automatically joins the shared ALB and uses the cluster wildcard certificate.

### Basic Installation

```hcl
install_argocd             = true
argocd_server_service_type = "LoadBalancer"
```

### With ALB Ingress (Recommended)

Domain and certificate configuration come from the centralized `base_domain` / `create_cluster_certificate` variables (see [Domain & Certificate Management](#domain--certificate-management)).

```hcl
# Domain and certificate (shared across all cluster ingresses)
base_domain                = "example.com"
create_cluster_certificate = true

# ArgoCD with ingress
install_argocd                = true
argocd_create_ingress         = true
argocd_ingress_subdomain      = "argocd"   # → argocd.{cluster_domain}
argocd_install_alb_controller = true
```

### Access ArgoCD

```bash
# Get admin password
terraform output -raw argocd_initial_admin_password

# With ingress
open https://argocd.$(terraform output -raw cluster_domain)

# Without ingress (port-forward)
kubectl port-forward svc/argocd-server -n argocd 8080:443
open https://localhost:8080
```

**📖 See [README-ARGOCD.md](README-ARGOCD.md) and [README-ARGOCD-INGRESS.md](README-ARGOCD-INGRESS.md) for full details.**

## Octopus ArgoCD Gateway

The Gateway bridges Octopus Deploy and ArgoCD, enabling ArgoCD syncs as part of Octopus deployment processes.

```hcl
# Automatically connects to ArgoCD when installed together
install_argocd                 = true
install_octopus_argocd_gateway = true
gateway_service_type           = "LoadBalancer"
```

```bash
# View setup instructions
terraform output gateway_octopus_setup_instructions
```

**📖 See [README-GATEWAY.md](README-GATEWAY.md) for full details.**

## External DNS

External DNS automatically creates and manages Route53 DNS records based on Kubernetes Service and Ingress annotations.

```hcl
install_external_dns        = true
external_dns_domain_filters = ["example.com"]
external_dns_policy         = "sync"    # or "upsert-only" for safer production use
external_dns_dry_run        = false
```

When enabled, ArgoCD and any application ingress with the `external-dns.alpha.kubernetes.io/hostname` annotation will have Route53 records created and managed automatically.

```bash
# Verify External DNS is running
kubectl get pods -n external-dns
kubectl logs -n external-dns -l app.kubernetes.io/name=external-dns --tail=50
```

**📖 See [README-EXTERNAL-DNS.md](README-EXTERNAL-DNS.md) and [docs/ALB-GROUPING-GUIDE.md](docs/ALB-GROUPING-GUIDE.md) for full details.**

## ECR Repositories

Creates per-service ECR repositories with lifecycle policies and a GitHub Actions IAM user for CI/CD image pushes.

```hcl
ecr_services = ["vote", "worker", "result", "d20", "name-generator"]

# GitHub Actions integration
ecr_create_github_actions_user           = true
ecr_store_credentials_in_secrets_manager = true
```

```bash
# View repository URLs
terraform output ecr_repository_urls

# View GitHub Actions setup instructions
terraform output github_secrets_setup_instructions

# Retrieve credentials from Secrets Manager
terraform output retrieve_github_credentials_command
```

If ECR repositories or the IAM user already exist in AWS and need to be imported into Terraform state, use the provided helper script:

```bash
# Update USER_NAME in cleanup.sh to match your eks_cluster_name, then:
./cleanup.sh
```

**📖 See [docs/ECR-CLEANUP-GUIDE.md](docs/ECR-CLEANUP-GUIDE.md) for image cleanup and destroy guidance.**

## Argo Rollouts

Installs Argo Rollouts for progressive delivery strategies (canary, blue-green).

```hcl
install_argo_rollouts               = true
argo_rollouts_dashboard_enabled     = true
argo_rollouts_dashboard_service_type = "ClusterIP"

# Optional: CloudWatch metrics access for automated analysis
create_argo_rollouts_irsa_role         = true
argo_rollouts_enable_cloudwatch_access = true
```

```bash
# Access dashboard via port-forward
kubectl port-forward svc/argo-rollouts-dashboard -n argo-rollouts 3100:3100
open http://localhost:3100

# Install kubectl plugin
curl -LO https://github.com/argoproj/argo-rollouts/releases/latest/download/kubectl-argo-rollouts-linux-amd64
chmod +x kubectl-argo-rollouts-linux-amd64
sudo mv kubectl-argo-rollouts-linux-amd64 /usr/local/bin/kubectl-argo-rollouts
```

## Octopus Agent

Installs the Octopus Kubernetes Agent as a **deployment target** (separate from the workers, which are used for running deployment tasks).

```hcl
install_octopus_agent = true

octopus_agent_environments      = ["development", "test", "production"]
octopus_agent_tags              = ["argocd", "argo-rollouts"]
octopus_agent_default_namespace = "octopus"

# Enable Kubernetes resource monitoring in Octopus UI
octopus_agent_k8s_monitor_enabled   = true
octopus_agent_k8s_monitor_grpc_url  = "grpc://your-instance.octopus.app:8443"
```

```bash
# Verify agent is running
kubectl get pods -n octopus-agent

# View full setup details
terraform output agent_setup_details
```

## Outputs

### View All Outputs

```bash
terraform output
```

### Key Outputs by Category

```bash
# EKS cluster
terraform output eks_cluster_name
terraform output eks_cluster_endpoint

# Domain and certificate (use in Helm charts and ingress manifests)
terraform output cluster_domain
terraform output cluster_certificate_arn
terraform output shared_alb_group_name
terraform output -raw helm_shared_alb_values   # Ready-to-use Helm values

# OIDC / trust policy
terraform output complete_trust_policy_example
terraform output eks_oidc_provider_arn

# Worker pool
terraform output worker_pool_id

# ArgoCD
terraform output -raw argocd_initial_admin_password
terraform output argocd_url
terraform output argocd_gateway_token           # For Gateway configuration

# ECR
terraform output ecr_repository_urls
terraform output github_secrets_setup_instructions

# Kubeconfig
terraform output kubeconfig_path
terraform output kubeconfig_aws_path
```

### Trust Policy Configuration

⚠️ **Critical**: Your ECS deployment role needs **both** OIDC providers (Octopus + EKS) in its trust policy for workers to function.

```bash
terraform output -raw complete_trust_policy_example | jq .
```

## Verification

### Workers

```bash
kubectl get pods -n octopus-workers
kubectl logs -n octopus-workers -l app=tentacle --tail=50
```

### NFS Storage

```bash
kubectl get storageclass
kubectl get pods -n kube-system -l app=csi-nfs-controller
```

### Kubeconfig

```bash
# Token-based (quick access, no AWS CLI required)
export KUBECONFIG=$(terraform output -raw kubeconfig_path)

# AWS-authenticated (recommended for daily use)
export KUBECONFIG=$(terraform output -raw kubeconfig_aws_path)

kubectl cluster-info
kubectl get nodes
```

See [KUBECONFIG-USAGE.md](KUBECONFIG-USAGE.md) for detailed kubeconfig guidance.

### Full IRSA Verification

```bash
terraform output -raw verify_irsa_connection | bash
```

### ArgoCD (if installed)

```bash
kubectl get pods -n argocd
terraform output argocd_url
```

### External DNS (if installed)

```bash
kubectl get pods -n external-dns
kubectl logs -n external-dns -l app.kubernetes.io/name=external-dns
```

### ECR (if enabled)

```bash
terraform output ecr_repository_urls
aws ecr describe-repositories --query 'repositories[*].repositoryName'
```

## Troubleshooting

### Workers Not Appearing in Octopus

1. Check pod status: `kubectl get pods -n octopus-workers`
2. Check logs: `kubectl logs -n octopus-workers -l app=tentacle`
3. Verify trust policy has both OIDC providers: `terraform output complete_trust_policy_example`

### IRSA Authentication Failures

```bash
aws iam list-open-id-connect-providers
terraform output -raw verify_oidc_provider | bash
```

### EFS Mount Issues

```bash
aws efs describe-mount-targets --file-system-id $(terraform output -raw efs_file_system_id)
kubectl get pods -n kube-system -l app=csi-nfs-controller
```

### ArgoCD Issues

See [README-ARGOCD.md](README-ARGOCD.md#troubleshooting).

### External DNS Not Creating Records

```bash
kubectl logs -n external-dns -l app.kubernetes.io/name=external-dns --tail=100
terraform output external_dns_iam_diagnostics
```

### ECR Image Cleanup Before Destroy

```bash
# Automatic via force_delete = true on ECR repositories
terraform destroy

# Manual fallback if needed
./ecr-cleanup-octopus-workers.sh
```

## File Structure

```
octopus-workers/
│
├── README.md                             # This file
├── CHANGELOG.md                          # Version history
├── KUBECONFIG-USAGE.md                   # Kubeconfig reference guide
├── README-ARGOCD.md                      # ArgoCD setup guide
├── README-ARGOCD-INGRESS.md             # ALB ingress setup guide
├── README-DOMAIN-CERTIFICATE.md         # Domain and certificate guide
├── README-EXTERNAL-DNS.md               # External DNS guide
├── README-GATEWAY.md                     # Octopus ArgoCD Gateway guide
│
├── .gitignore
├── Makefile                              # Common automation commands
│
├── versions.tf                           # Terraform and provider version constraints
├── providers.tf                          # Provider configurations (AWS, K8s, Helm, Octopus)
│
├── variables.tf                          # Core variables (EKS, NFS, Octopus, IAM)
├── variables-common.tf                   # Common variables (tags, environment)
├── variables-argocd.tf                   # ArgoCD variables
├── variables-argocd-ingress.tf           # ArgoCD ALB ingress variables
├── variables-domain-certificate.tf       # Domain, certificate, and shared ALB variables
├── variables-external-dns.tf             # External DNS variables
├── variables-gateway.tf                  # Octopus ArgoCD Gateway variables
├── variables-argo-rollouts.tf            # Argo Rollouts variables
├── variables-agent.tf                    # Octopus agent deployment target variables
├── variables-sandbox-ecr.tf             # ECR repository variables
│
├── octopus-worker.tf                     # Core resources (EKS, EFS, workers, NFS)
├── argocd.tf                             # ArgoCD Helm release and IAM
├── argocd-ingress.tf                     # ArgoCD ALB ingress and Load Balancer Controller
├── domain-certificate.tf                 # Wildcard certificate, Route53 zone, shared ALB config
├── external-dns.tf                       # External DNS Helm release and IAM
├── octopus-argocd-gateway.tf            # Octopus ArgoCD Gateway Helm release
├── argo-rollouts.tf                      # Argo Rollouts Helm release and IAM
├── octopus-agent.tf                      # Octopus Kubernetes Agent deployment target
├── octopus-environments.tf              # Octopus environment resources
├── sandbox-ecr.tf                        # ECR repositories, lifecycle policies, IAM user
│
├── outputs.tf                            # Core outputs (EKS, OIDC, trust policy, workers)
├── outputs-argocd.tf                     # ArgoCD outputs
├── outputs-argocd-ingress.tf            # ArgoCD ingress outputs
├── outputs-domain-certificate.tf        # Domain, certificate, shared ALB outputs
├── outputs-external-dns.tf              # External DNS outputs
├── outputs-gateway.tf                    # Gateway outputs
├── outputs-sandbox-ecr.tf              # ECR and GitHub Actions outputs
├── outputs-agent.tf                      # Octopus agent outputs
│
├── terraform.tfvars.example             # Full configuration reference
├── alb-controller-iam-policy.json       # IAM policy for AWS Load Balancer Controller
│
├── kubeconfig.tpl                        # Kubeconfig template (token auth)
├── kubeconfig-aws.tpl                    # Kubeconfig template (AWS CLI auth)
├── argocd-info.tpl                       # ArgoCD connection info template
├── argo-rollouts-info.tpl               # Argo Rollouts info template
├── cluster-domain-config.tpl            # Cluster domain config summary template
├── ingress-template.tpl                  # Kubernetes ingress manifest template
├── external-dns-info.tpl                # External DNS info template
├── ecr-cleanup.sh.tpl                   # ECR cleanup script template (generated on apply)
│
├── argocd-values.yaml.example           # Sample ArgoCD Helm values
├── gateway-values.yaml.example          # Sample Gateway Helm values
├── nfs-sc.yaml                           # NFS StorageClass reference
├── cleanup.sh                            # Import existing IAM resources into Terraform state
├── test-argocd-grpc.sh                  # ArgoCD gRPC connectivity test script
│
└── docs/
    ├── ALB-GROUPING-GUIDE.md            # Shared ALB and External DNS guide
    ├── ECR-CLEANUP-GUIDE.md             # ECR image cleanup and destroy guide
    ├── EFS-CONFIGURATION-GUIDE.md       # EFS configuration and tuning guide
    ├── FILE-STRUCTURE.md                 # Detailed file structure documentation
    ├── NFS-QUICK-REFERENCE.md           # NFS CSI driver quick reference
    ├── OCTOPUS-WORKER-SETUP.md          # Comprehensive worker setup guide
    └── TERRAFORM-BEST-PRACTICES.md      # Terraform patterns and best practices
```

## Clean Up

```bash
# Review what will be destroyed
terraform plan -destroy

# Destroy all resources
terraform destroy
```

This will delete (if created by Terraform):
- EKS cluster
- EFS file system
- IAM roles and policies
- ECR repositories and all images (`force_delete = true`)
- GitHub Actions IAM user and access keys
- Octopus worker pool and workers
- ArgoCD installation
- External DNS installation
- Argo Rollouts installation
- Route53 hosted zone (if `create_cluster_domain = true`)
- ACM certificate

> **Note:** ECR repositories use `force_delete = true` and will be deleted including all images. If `terraform destroy` fails on ECR resources, run `./ecr-cleanup-<cluster-name>.sh` (generated on apply) then retry. See [docs/ECR-CLEANUP-GUIDE.md](docs/ECR-CLEANUP-GUIDE.md).

## Security Considerations

1. Never commit `terraform.tfvars` — it contains secrets
2. Use remote state (S3 + DynamoDB) for team collaboration
3. Change the ArgoCD default admin password immediately after installation
4. Use IRSA instead of static AWS credentials wherever possible
5. Apply least-privilege IAM policies
6. Use `external_dns_policy = "upsert-only"` in production to prevent accidental DNS record deletion

## Cost Optimization

- **EKS Auto Mode** scales to zero nodes when workers are idle
- **Shared ALB** (`shared_alb_group_name`) serves all cluster ingresses from a single load balancer (~$16/month regardless of app count)
- **Wildcard ACM certificate** covers all subdomains at no extra cost
- **EFS lifecycle policies** automatically move infrequently accessed files to cheaper IA storage (up to 92% savings)

## Additional Resources

- [Octopus Deploy Documentation](https://octopus.com/docs)
- [EKS Auto Mode Documentation](https://docs.aws.amazon.com/eks/latest/userguide/automode.html)
- [ArgoCD Documentation](https://argo-cd.readthedocs.io/)
- [Argo Rollouts Documentation](https://argo-rollouts.readthedocs.io/)
- [EFS CSI Driver](https://github.com/kubernetes-csi/csi-driver-nfs)
- [External DNS](https://github.com/kubernetes-sigs/external-dns)
- [AWS Load Balancer Controller](https://kubernetes-sigs.github.io/aws-load-balancer-controller/)