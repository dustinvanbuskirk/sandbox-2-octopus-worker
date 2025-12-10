# Octopus Deploy EKS Auto Mode Workers

Automated deployment of Octopus Deploy workers on AWS EKS Auto Mode with NFS storage and AWS OIDC authentication.

## Quick Start

```bash
# 1. Copy example configuration
cp terraform.tfvars.example terraform.tfvars

# 2. Edit configuration with your values
vim terraform.tfvars

# 3. Initialize Terraform
terraform init

# 4. Review planned changes
terraform plan

# 5. Deploy
terraform apply

# 6. Get trust policy for your ECS deployment role
terraform output -raw complete_trust_policy_example | jq .

# 7. Use generated kubeconfig (automatic)
export KUBECONFIG=$(terraform output -raw kubeconfig_path)

# 8. Verify workers
kubectl get pods -n octopus-workers
```

## Features

- ✅ **EKS Auto Mode** - Fully managed Kubernetes with automatic node scaling
- ✅ **Automatic EFS Creation** - Shared NFS storage with lifecycle management
- ✅ **NFS CSI Driver** (v4.12.1) - Dynamic persistent volume provisioning via Helm
- ✅ **Octopus Workers** - Pre-configured with OIDC authentication, named after cluster
- ✅ **Smart Detection** - Automatically uses existing resources when available
- ✅ **Dual OIDC Support** - Configures both Octopus and EKS OIDC providers
- ✅ **Local Kubeconfig** - Two kubeconfig files generated for troubleshooting
- ✅ **Production Ready** - AWS best practices built-in

## What Gets Created

### AWS Resources
- EKS Auto Mode Cluster (optional)
- EFS File System with mount targets (optional)
- Security groups for EFS access
- IAM roles for worker service account (IRSA)

### Kubernetes Resources
- Namespace: `octopus-workers`
- NFS CSI Driver via Helm (v4.12.1)
- StorageClass (set as default)
- Service account with IAM role annotation
- Cluster admin service account for debugging
- Octopus worker deployment (2 replicas)
- Local kubeconfig files (token-based and AWS-based)

### Octopus Resources
- Worker pool (creates if doesn't exist)
- Registered workers named after cluster (e.g., `octopus-workers-0`)

## Prerequisites

- AWS CLI configured
- kubectl installed
- helm installed
- Terraform >= 1.0
- Octopus Cloud instance
- Octopus API key
- Existing VPC with subnets
- **Existing ECS deployment role** (trust policy will be updated)

## File Structure

```
.
├── README.md                      # This file
├── .gitignore                     # Git ignore patterns
├── versions.tf                    # Terraform and provider versions
├── providers.tf                   # Provider configurations
├── variables.tf                   # All variable definitions
├── variables-common.tf            # Common variables (tags, etc.)
├── outputs.tf                     # All output definitions
├── octopus-worker.tf              # Main resource definitions
├── terraform.tfvars.example       # Example configuration
├── kubeconfig.tpl                 # Kubeconfig template (token auth)
├── kubeconfig-aws.tpl             # Kubeconfig template (AWS auth)
├── nfs-sc.yaml                    # StorageClass reference
├── Makefile                       # Common operations
│
└── docs/                          # Additional documentation
    ├── OCTOPUS-WORKER-SETUP.md
    ├── EFS-CONFIGURATION-GUIDE.md
    ├── NFS-QUICK-REFERENCE.md
    └── TERRAFORM-BEST-PRACTICES.md
```

## Configuration

### Basic Configuration

```hcl
# terraform.tfvars
aws_region              = "us-east-1"
aws_account_id          = "123456789012"
vpc_id                  = "vpc-xxx"
subnet_ids              = ["subnet-1", "subnet-2", "subnet-3"]
octopus_server_url      = "https://your-instance.octopus.app"
octopus_polling_url     = "https://polling.your-instance.octopus.app"
octopus_api_key         = "API-XXX"
oidc_role_arn           = "arn:aws:iam::123456789012:role/ecsCodeDeployRole"
create_eks_cluster      = true
create_efs              = true
install_nfs_csi_driver  = true
```

### Advanced Configuration

See `terraform.tfvars.example` for all available options including:
- EFS performance tuning
- Custom worker configurations
- Network settings
- Tagging strategies

## Critical: Trust Policy Configuration

⚠️ **IMPORTANT**: After deployment, you MUST update your ECS deployment role's trust policy to include BOTH OIDC providers:

1. **Get the complete trust policy:**
   ```bash
   terraform output -raw complete_trust_policy_example | jq .
   ```

2. **Apply to your ECS deployment role** via AWS Console or CLI:
   ```bash
   # Get your role name from the ARN in terraform.tfvars
   ROLE_NAME="ecsCodeDeployRole"
   
   # Get the trust policy
   terraform output -raw complete_trust_policy_example > trust-policy.json
   
   # Update the role
   aws iam update-assume-role-policy \
     --role-name $ROLE_NAME \
     --policy-document file://trust-policy.json
   ```

The trust policy includes:
- **Octopus OIDC Provider**: Allows Octopus to assume the role
- **EKS OIDC Provider**: Allows worker pods to assume the role

## Usage Scenarios

### Scenario 1: Complete New Setup (Recommended)
Creates everything: EKS cluster, EFS, NFS driver, workers

```hcl
create_eks_cluster     = true
create_efs             = true
create_worker_pool     = true
install_nfs_csi_driver = true
```

### Scenario 2: Use Existing Cluster
Use existing EKS cluster, create EFS and workers

```hcl
create_eks_cluster = false
eks_cluster_name   = "my-existing-cluster"
create_efs         = true
```

### Scenario 3: Use Existing EFS
Use existing infrastructure, just deploy workers

```hcl
create_eks_cluster = false
create_efs         = false
nfs_server         = "fs-xxx.efs.us-east-1.amazonaws.com"
```

### Scenario 4: No Shared Storage
Deploy workers without NFS storage

```hcl
install_nfs_csi_driver = false
create_efs             = false
```

## Outputs

After deployment, Terraform provides useful outputs:

```bash
# Get complete trust policy
terraform output -raw complete_trust_policy_example | jq .

# Get OIDC provider information
terraform output octopus_oidc_provider
terraform output eks_oidc_provider_arn

# Get worker pool ID
terraform output worker_pool_id

# Get EFS details
terraform output efs_file_system_id
terraform output efs_dns_name

# Get kubeconfig
terraform output -raw kubeconfig > ~/.kube/config-octopus-workers

# Get summary
terraform output summary
```

## Verification

```bash
# Check workers
kubectl get pods -n octopus-workers

# Check NFS CSI driver
kubectl get pods -n kube-system -l app=csi-nfs-controller

# Check StorageClass
kubectl get storageclass

# Check EFS
aws efs describe-file-systems

# Check nodes (Auto Mode creates them automatically)
kubectl get nodes

# Verify OIDC configuration
terraform output -raw verify_irsa_connection | bash
```

## Updating

```bash
# Update worker count
terraform apply -var="octopus_worker_count=4"

# Update EFS lifecycle policy
terraform apply -var="efs_transition_to_ia=AFTER_7_DAYS"

# Restart workers
kubectl rollout restart deployment octopus-worker -n octopus-workers
```

## Cleanup

```bash
# Destroy all resources
terraform destroy

# Or destroy specific resources
terraform destroy -target=helm_release.octopus_worker
```

## Cost Estimate

**Typical monthly costs:**
- EKS Cluster: ~$73/month
- Compute (intermittent): ~$10-30/month
- EFS (50GB with lifecycle): ~$5-15/month
- **Total**: ~$88-118/month

Cost savings through:
- Auto Mode scales to zero when idle
- EFS lifecycle management (92% savings on inactive files)
- No over-provisioning

## Troubleshooting

### Common Issues

**Provider namespace error:**
```bash
rm -rf .terraform .terraform.lock.hcl
terraform init -upgrade
```

**Worker pool already exists:**
```hcl
create_worker_pool = false
```

**EFS mount fails:**
```bash
# Check security groups
aws efs describe-mount-targets --file-system-id fs-xxx
```

**StorageClass issues:**
```bash
kubectl get storageclass
kubectl describe storageclass nfs-csi-storageclass
```

**Trust policy issues:**
```bash
# Verify both OIDC providers are in trust policy
terraform output -raw verify_oidc_detailed
```

See `docs/OCTOPUS-WORKER-SETUP.md` for detailed troubleshooting.

## Documentation

- **[Setup Guide](docs/OCTOPUS-WORKER-SETUP.md)** - Comprehensive setup instructions
- **[EFS Configuration](docs/EFS-CONFIGURATION-GUIDE.md)** - EFS deep dive
- **[NFS Quick Reference](docs/NFS-QUICK-REFERENCE.md)** - Common NFS commands
- **[Best Practices](docs/TERRAFORM-BEST-PRACTICES.md)** - Terraform best practices

## Best Practices

### Security
- ✅ Store sensitive values in environment variables or secret management
- ✅ Enable encryption at rest (enabled by default)
- ✅ Use IAM roles instead of access keys (IRSA)
- ✅ Restrict VPC security groups
- ✅ Update trust policies for dual OIDC support

### Cost Optimization
- ✅ Use EFS lifecycle management (enabled by default)
- ✅ Use elastic throughput mode (enabled by default)
- ✅ Monitor and right-size worker count
- ✅ Use Auto Mode for automatic cost optimization

### Operations
- ✅ Use remote state backend for team collaboration
- ✅ Tag all resources consistently
- ✅ Document custom configurations
- ✅ Test changes in non-production first
- ✅ Verify trust policies after deployment

## Remote State (Recommended)

For team collaboration, configure remote state:

```hcl
# versions.tf
terraform {
  backend "s3" {
    bucket         = "my-terraform-state"
    key            = "octopus-workers/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "terraform-lock"
  }
}
```

## Makefile Commands

Common operations are available via Makefile:

```bash
make help           # Show all available commands
make init           # Initialize Terraform
make plan           # Generate execution plan
make apply          # Apply changes
make verify         # Verify deployment
make kubectl-config # Configure kubectl
make destroy        # Destroy all resources
```

## Contributing

When making changes:
1. Update variable descriptions
2. Update output descriptions
3. Update documentation
4. Test in non-production
5. Update CHANGELOG

## Support

- **Documentation**: See docs/ directory
- **Issues**: File via GitHub Issues
- **Octopus Support**: https://octopus.com/support
- **Community**: https://octopus.com/slack

## Version

- **Terraform**: >= 1.0
- **AWS Provider**: ~> 5.0
- **Kubernetes Provider**: ~> 2.23
- **Helm Provider**: ~> 2.11
- **Octopus Deploy Provider**: ~> 1.5 (Official - OctopusDeploy/octopusdeploy)
- **Time Provider**: ~> 0.9
- **NFS CSI Driver**: v4.12.1 (via Helm)

## License

See LICENSE file.

## Changelog

See CHANGELOG.md for version history.