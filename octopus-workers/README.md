# Octopus Deploy EKS Auto Mode Workers

This Terraform configuration deploys Octopus Deploy workers on AWS EKS Auto Mode with optional NFS storage support and ArgoCD integration.

## Features

- ✅ **EKS Auto Mode**: Fully managed, serverless Kubernetes cluster
- ✅ **Octopus Workers**: Kubernetes-based workers with OIDC authentication
- ✅ **NFS Storage**: Optional shared persistent storage using AWS EFS or existing NFS
- ✅ **IRSA Support**: IAM Roles for Service Accounts for secure AWS access
- ✅ **ArgoCD Integration**: Optional GitOps deployment tool installation
- ✅ **Octopus ArgoCD Gateway**: Bridge service for Octopus-ArgoCD integration
- ✅ **Flexible Configuration**: Use existing or create new clusters, storage, and worker pools
- ✅ **Production Ready**: High availability, monitoring, and security best practices

## Table of Contents

- [Architecture](#architecture)
- [Prerequisites](#prerequisites)
- [Quick Start](#quick-start)
- [Configuration](#configuration)
- [ArgoCD Integration](#argocd-integration)
- [Outputs](#outputs)
- [Verification](#verification)
- [Troubleshooting](#troubleshooting)

## Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                        AWS Cloud                             │
│                                                              │
│  ┌────────────────────────────────────────────────────┐    │
│  │              EKS Auto Mode Cluster                  │    │
│  │                                                      │    │
│  │  ┌──────────────────┐      ┌──────────────────┐   │    │
│  │  │  Octopus Workers │      │     ArgoCD       │   │    │
│  │  │   (Optional HA)  │      │   (Optional)     │   │    │
│  │  │                  │      │                  │   │    │
│  │  │  - OIDC Auth     │      │  - GitOps        │   │    │
│  │  │  - IRSA          │      │  - ECR Access    │   │    │
│  │  │  - NFS Storage   │      │  - HA Support    │   │    │
│  │  └──────────────────┘      └──────────────────┘   │    │
│  │                                                      │    │
│  │  ┌──────────────────────────────────────────┐     │    │
│  │  │         NFS CSI Driver                    │     │    │
│  │  │    (Optional - for shared storage)        │     │    │
│  │  └──────────────────────────────────────────┘     │    │
│  └────────────────────────────────────────────────────┘    │
│                                                              │
│  ┌────────────────────────────────────────────────────┐    │
│  │         AWS EFS (Optional NFS Server)              │    │
│  │  - Multi-AZ                                         │    │
│  │  - Elastic Throughput                               │    │
│  │  - Lifecycle Management                             │    │
│  └────────────────────────────────────────────────────┘    │
│                                                              │
│  ┌────────────────────────────────────────────────────┐    │
│  │         IAM OIDC Providers                          │    │
│  │  - EKS OIDC (for IRSA)                             │    │
│  │  - Octopus OIDC (for deployments)                  │    │
│  └────────────────────────────────────────────────────┘    │
│                                                              │
└─────────────────────────────────────────────────────────────┘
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
- **Octopus Deploy** instance (Cloud or self-hosted)

### AWS Requirements

- AWS Account with appropriate permissions
- VPC with at least 2 subnets in different AZs
- AWS credentials configured (`aws configure`)

### Octopus Deploy Requirements

- Octopus Deploy API key
- Space configured in Octopus
- OIDC account configured (if using OIDC authentication)

## Quick Start

### 1. Clone and Configure

```bash
# Copy example variables
cp terraform.tfvars.example terraform.tfvars

# Edit with your values
vim terraform.tfvars
```

### 2. Minimum Required Configuration

```hcl
# terraform.tfvars
aws_region     = "us-east-1"
aws_account_id = "123456789012"

# VPC Configuration
vpc_id = "vpc-xxxxx"
subnet_ids = ["subnet-xxxxx", "subnet-yyyyy", "subnet-zzzzz"]

# Octopus Configuration
octopus_server_url  = "https://your-instance.octopus.app"
octopus_polling_url = "https://polling.your-instance.octopus.app"
octopus_api_key     = "API-XXXXXXXXXXXXXXXX"
octopus_space_name  = "Default"

# IAM Role for ECS deployments
oidc_role_arn = "arn:aws:iam::123456789012:role/ecsCodeDeployRole"
```

### 3. Deploy

```bash
# Initialize Terraform
terraform init

# Review plan
terraform plan

# Apply configuration
terraform apply
```

### 4. Verify Deployment

```bash
# Configure kubectl
aws eks update-kubeconfig --name octopus-workers --region us-east-1

# Check workers
kubectl get pods -n octopus-workers

# Check nodes (Auto Mode)
kubectl get nodes
```

## Configuration

### Basic Configuration Options

#### Create New EKS Cluster
```hcl
create_eks_cluster  = true
eks_cluster_name    = "octopus-workers"
eks_cluster_version = "1.31"
```

#### Use Existing EKS Cluster
```hcl
create_eks_cluster = false
eks_cluster_name   = "my-existing-cluster"
```

#### NFS Storage with AWS EFS
```hcl
install_nfs_csi_driver = true
create_efs             = true
efs_throughput_mode    = "elastic"
```

#### Use Existing NFS Server
```hcl
install_nfs_csi_driver = true
create_efs             = false
nfs_server             = "nfs.example.com"
nfs_share_path         = "/exports/octopus"
```

#### High Availability Workers
```hcl
octopus_worker_count = 3
```

### Advanced Configuration

See `terraform.tfvars.example` for comprehensive examples including:
- IRSA configuration
- EFS performance tuning
- Storage class customization
- Worker pool management

## ArgoCD Integration

This configuration includes optional ArgoCD installation for GitOps workflows.

### Enable ArgoCD

```hcl
# Basic ArgoCD installation
install_argocd             = true
argocd_server_service_type = "LoadBalancer"
argocd_domain              = "argocd.example.com"
```

### ArgoCD with ALB Ingress

```hcl
# ArgoCD with ALB Ingress, Route53, and ACM
install_argocd            = true
argocd_create_ingress     = true
argocd_route53_zone_name  = "example.com"
argocd_ingress_subdomain  = "argocd"
argocd_create_certificate = true
```

**Features:**
- ✅ Automatic ACM SSL/TLS certificate
- ✅ Route53 DNS record creation
- ✅ AWS Load Balancer Controller installation
- ✅ Production-ready HTTPS access
- ✅ Automatic Gateway URL configuration

### Access ArgoCD

```bash
# With ingress
open https://argocd.example.com

# Get admin password
terraform output -raw argocd_initial_admin_password

# Or via service (without ingress)
kubectl get svc argocd-server -n argocd

# Or port-forward
kubectl port-forward svc/argocd-server -n argocd 8080:443
```

**📖 For detailed ArgoCD setup and usage, see [README-ARGOCD.md](README-ARGOCD.md)**

**📖 For ALB Ingress configuration, see [README-ARGOCD-INGRESS.md](README-ARGOCD-INGRESS.md)**

## Octopus ArgoCD Gateway

The Gateway enables seamless integration between Octopus Deploy and ArgoCD.

### Enable Gateway

```hcl
# With auto-configured ArgoCD
install_argocd                 = true
install_octopus_argocd_gateway = true
gateway_service_type           = "LoadBalancer"
```

### Access Gateway

```bash
# Get service details
kubectl get svc octopus-argocd-gateway -n octopus-argocd-gateway

# View setup instructions
terraform output gateway_octopus_setup_instructions
```

**📖 For detailed Gateway setup and usage, see [README-GATEWAY.md](README-GATEWAY.md)**

## Outputs

### View All Outputs
```bash
terraform output
```

### Key Outputs

```bash
# EKS cluster information
terraform output eks_cluster_name
terraform output eks_cluster_endpoint

# OIDC provider details
terraform output eks_oidc_provider_arn
terraform output complete_trust_policy_example

# Worker pool information
terraform output worker_pool_id

# ArgoCD information (if installed)
terraform output argocd_initial_admin_password
terraform output argocd_configuration

# Verification commands
terraform output verify_workers
terraform output verify_irsa_connection
```

### Trust Policy Configuration

**⚠️ CRITICAL**: Your ECS deployment role needs BOTH OIDC providers in its trust policy:

```bash
# Get the complete trust policy
terraform output -raw complete_trust_policy_example | jq .

# Apply to your ECS role via AWS Console or CLI
```

## Verification

### Check Octopus Workers

```bash
# View worker pods
kubectl get pods -n octopus-workers

# Check worker logs
kubectl logs -n octopus-workers -l app=tentacle

# Verify workers in Octopus UI
# Infrastructure → Workers
```

### Check EKS Auto Mode

```bash
# View auto-provisioned nodes
kubectl get nodes

# Check node details
kubectl describe nodes
```

### Check NFS Storage

```bash
# View StorageClass
kubectl get storageclass

# Check EFS (if created)
aws efs describe-file-systems

# View CSI driver pods
kubectl get pods -n kube-system -l app=csi-nfs-controller
```

### Verify IRSA

```bash
# Run comprehensive IRSA verification
terraform output -raw verify_irsa_connection | bash

# Quick check
kubectl get sa octopus-worker -n octopus-workers -o yaml
```

### Verify ArgoCD (if installed)

```bash
# Check ArgoCD pods
kubectl get pods -n argocd

# Get admin password
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d

# Check service
kubectl get svc argocd-server -n argocd
```

## Troubleshooting

### Workers Not Appearing in Octopus

1. **Check worker pods:**
   ```bash
   kubectl get pods -n octopus-workers
   kubectl logs -n octopus-workers -l app=tentacle
   ```

2. **Verify API key and URLs:**
   ```bash
   # Check Helm values
   helm get values octopus-worker -n octopus-workers
   ```

3. **Check network connectivity:**
   ```bash
   # Test polling URL from pod
   kubectl exec -n octopus-workers <pod-name> -- curl -v https://polling.your-instance.octopus.app
   ```

### IRSA Authentication Failures

1. **Verify OIDC providers exist:**
   ```bash
   aws iam list-open-id-connect-providers
   ```

2. **Check trust policy on ECS role:**
   ```bash
   aws iam get-role --role-name <your-ecs-role> --query 'Role.AssumeRolePolicyDocument'
   ```

3. **Test from pod:**
   ```bash
   kubectl exec -n octopus-workers <pod-name> -- aws sts get-caller-identity
   ```

### EFS Mount Issues

1. **Check mount targets:**
   ```bash
   aws efs describe-mount-targets --file-system-id <fs-id>
   ```

2. **Verify security groups:**
   ```bash
   # Ensure port 2049 is open from EKS nodes to EFS
   aws ec2 describe-security-groups --group-ids <efs-sg-id>
   ```

3. **Check CSI driver:**
   ```bash
   kubectl get pods -n kube-system -l app=csi-nfs-controller
   kubectl logs -n kube-system -l app=csi-nfs-controller
   ```

### EKS Auto Mode Issues

1. **Check cluster status:**
   ```bash
   aws eks describe-cluster --name octopus-workers
   ```

2. **View compute configuration:**
   ```bash
   aws eks describe-cluster --name octopus-workers \
     --query 'cluster.computeConfig' --output json
   ```

3. **Check pod scheduling:**
   ```bash
   kubectl get events -n octopus-workers --sort-by='.lastTimestamp'
   ```

### ArgoCD Issues

For ArgoCD-specific troubleshooting, see [README-ARGOCD.md](README-ARGOCD.md#troubleshooting)

## File Structure

```
.
├── README.md                           # This file
├── README-ARGOCD.md                    # ArgoCD integration guide
├── README-ARGOCD-INGRESS.md            # ALB Ingress setup guide
├── README-GATEWAY.md                   # Gateway integration guide
├── argocd.tf                           # ArgoCD resources
├── argocd-ingress.tf                   # ALB Ingress, Route53, ACM
├── argocd-info.tpl                     # ArgoCD connection info template
├── argocd-values.yaml.example          # Sample ArgoCD Helm values
├── octopus-argocd-gateway.tf           # Gateway resources
├── gateway-info.tpl                    # Gateway connection info template
├── gateway-values.yaml.example         # Sample Gateway Helm values
├── octopus-worker.tf                   # Main EKS and worker resources
├── outputs.tf                          # Main outputs
├── outputs-argocd.tf                   # ArgoCD outputs
├── outputs-argocd-ingress.tf           # Ingress outputs
├── outputs-gateway.tf                  # Gateway outputs
├── providers.tf                        # Provider configurations
├── variables.tf                        # Resource variables
├── variables-common.tf                 # Common variables (tags, etc.)
├── variables-argocd.tf                 # ArgoCD variables
├── variables-argocd-ingress.tf         # Ingress variables
├── variables-gateway.tf                # Gateway variables
├── versions.tf                         # Terraform version constraints
├── terraform.tfvars.example            # Example configuration
├── alb-controller-iam-policy.json      # ALB Controller IAM policy
├── kubeconfig.tpl                      # Kubeconfig template (token auth)
└── kubeconfig-aws.tpl                  # Kubeconfig template (AWS auth)
```

## Clean Up

To destroy all resources:

```bash
# Review what will be destroyed
terraform plan -destroy

# Destroy resources
terraform destroy
```

**Note**: This will delete:
- EKS cluster (if created by Terraform)
- EFS file system (if created)
- IAM roles (if created)
- Octopus worker pool (if created and managed)
- ArgoCD installation (if installed)

## Security Considerations

1. **API Keys**: Never commit `terraform.tfvars` with real API keys
2. **State Files**: Use remote state (S3 + DynamoDB) for team collaboration
3. **OIDC Trust Policies**: Ensure least privilege access
4. **Network Security**: Use security groups to restrict access
5. **EFS Encryption**: EFS is encrypted at rest by default
6. **ArgoCD**: Change default admin password immediately after installation
7. **Secrets Management**: Consider using AWS Secrets Manager or external secrets operators

## Cost Optimization

### EKS Auto Mode
- Pay only for pods you run (no node costs)
- Automatic bin packing and scaling
- No wasted capacity

### EFS
- Use Elastic throughput mode (default)
- Enable lifecycle policies to move to IA storage
- Consider Bursting mode for development

### Worker Count
- Start with 1-2 workers
- Scale based on deployment frequency
- Use horizontal pod autoscaling if needed

## Contributing

When contributing:
1. Follow existing code style
2. Update documentation
3. Test with multiple scenarios
4. Add examples for new features

## Support

For issues:
- **Octopus Deploy**: https://help.octopus.com
- **AWS EKS**: https://docs.aws.amazon.com/eks/
- **ArgoCD**: https://argo-cd.readthedocs.io/

## License

This configuration is provided as-is for use with Octopus Deploy.

## Related Resources

- [Octopus Deploy Documentation](https://octopus.com/docs)
- [EKS Auto Mode Documentation](https://docs.aws.amazon.com/eks/latest/userguide/automode.html)
- [Kubernetes Documentation](https://kubernetes.io/docs/)
- [ArgoCD Documentation](https://argo-cd.readthedocs.io/)
- [EFS CSI Driver](https://github.com/kubernetes-sigs/aws-efs-csi-driver)
- [NFS CSI Driver](https://github.com/kubernetes-csi/csi-driver-nfs)