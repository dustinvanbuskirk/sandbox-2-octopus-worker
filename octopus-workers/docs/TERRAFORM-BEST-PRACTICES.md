# Terraform Best Practices

This document outlines the Terraform best practices implemented in this project and provides guidance for maintaining and extending the codebase.

## File Organization

### Recommended Structure

```
.
├── .gitignore                     # Exclude sensitive and temporary files
├── README.md                      # Quick start and overview
├── CHANGELOG.md                   # Version history
├── Makefile                       # Common operations
│
├── versions.tf                    # Terraform and provider versions
├── providers.tf                   # Provider configurations
├── variables.tf                   # Input variables (resource-specific)
├── variables-common.tf            # Common variables (tags, environment)
├── outputs.tf                     # Output definitions
├── octopus-worker.tf              # Main resources
├── terraform.tfvars.example       # Example configuration
│
└── docs/                          # Additional documentation
    ├── OCTOPUS-WORKER-SETUP.md
    ├── MIGRATION-GUIDE.md
    └── ...
```

### File Purposes

| File | Purpose | Best Practice |
|------|---------|---------------|
| `versions.tf` | Version constraints | Always specify minimum versions |
| `providers.tf` | Provider configs | Separate from resources |
| `variables.tf` | Variable definitions | Group by resource type |
| `outputs.tf` | Output definitions | Include descriptions |
| `*.tf` | Resources | One resource type per file |
| `.gitignore` | Exclude files | Never commit secrets |
| `Makefile` | Automation | Common tasks only |

## Variable Management

### Variable Definitions

**Good:**
```hcl
variable "eks_cluster_name" {
  description = "Name of the EKS cluster"
  type        = string
  default     = "octopus-workers"
  
  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9-]{0,99}$", var.eks_cluster_name))
    error_message = "Cluster name must start with letter, contain only alphanumerics and hyphens, max 100 chars."
  }
}
```

**Avoid:**
```hcl
variable "name" {
  type = string
}
```

### Variable Best Practices

1. **Always Include Descriptions**
   ```hcl
   description = "Clear, concise description of what this variable controls"
   ```

2. **Use Appropriate Types**
   ```hcl
   type = string        # Single value
   type = number        # Numeric value
   type = bool          # True/false
   type = list(string)  # List of strings
   type = map(string)   # Key-value pairs
   type = object({})    # Complex structure
   ```

3. **Provide Sensible Defaults**
   ```hcl
   default = "sensible-value"  # For optional variables
   # No default for required variables
   ```

4. **Add Validation Rules**
   ```hcl
   validation {
     condition     = var.environment == "dev" || var.environment == "prod"
     error_message = "Environment must be dev or prod."
   }
   ```

5. **Mark Sensitive Variables**
   ```hcl
   variable "api_key" {
     type      = string
     sensitive = true  # Prevents display in logs
   }
   ```

## Output Management

### Output Best Practices

**Good:**
```hcl
output "eks_cluster_name" {
  description = "Name of the EKS cluster (use for kubectl config)"
  value       = local.cluster_name
}

output "worker_pool_id" {
  description = "Octopus worker pool ID - use this in main deployment"
  value       = local.worker_pool_id
}
```

**Categorize Outputs:**
```hcl
# ============================================================================
# EKS Cluster Outputs
# ============================================================================
output "eks_cluster_name" { ... }
output "eks_cluster_endpoint" { ... }

# ============================================================================
# Storage Outputs
# ============================================================================
output "efs_file_system_id" { ... }
```

**Mark Sensitive Outputs:**
```hcl
output "kubeconfig" {
  value     = "..."
  sensitive = true  # Prevents display in console
}
```

## Resource Management

### Resource Naming

**Use Descriptive Names:**
```hcl
# Good
resource "aws_efs_file_system" "octopus_workers" { ... }
resource "kubernetes_namespace" "octopus_workers" { ... }

# Avoid
resource "aws_efs_file_system" "efs" { ... }
resource "kubernetes_namespace" "ns" { ... }
```

### Resource Organization

**Group Related Resources:**
```hcl
# EFS Resources
resource "aws_efs_file_system" "octopus_workers" { ... }
resource "aws_efs_mount_target" "octopus_workers" { ... }
resource "aws_security_group" "efs" { ... }

# Kubernetes Resources
resource "kubernetes_namespace" "octopus_workers" { ... }
resource "kubernetes_service_account" "octopus_worker" { ... }
```

### Use Locals for Computed Values

**Good:**
```hcl
locals {
  nfs_server_address = var.nfs_server != "" ? var.nfs_server : aws_efs_file_system.octopus_workers[0].dns_name
  common_tags = merge(var.tags, { ManagedBy = "Terraform" })
}

resource "kubernetes_manifest" "nfs_storage_class" {
  parameters = {
    server = local.nfs_server_address  # Use local
  }
}
```

**Avoid:**
```hcl
resource "kubernetes_manifest" "nfs_storage_class" {
  parameters = {
    server = var.nfs_server != "" ? var.nfs_server : aws_efs_file_system.octopus_workers[0].dns_name  # Too complex
  }
}
```

## State Management

### Remote State Backend

**Always use remote state for teams:**

```hcl
# versions.tf
terraform {
  backend "s3" {
    bucket         = "my-terraform-state"
    key            = "octopus-workers/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "terraform-state-lock"
  }
}
```

**Benefits:**
- Team collaboration
- State locking
- Encryption at rest
- Version history
- Disaster recovery

### State Best Practices

1. **Never Commit State Files**
   ```gitignore
   *.tfstate
   *.tfstate.*
   ```

2. **Enable State Locking**
   ```hcl
   dynamodb_table = "terraform-lock"
   ```

3. **Use Workspaces for Environments**
   ```bash
   terraform workspace new dev
   terraform workspace new staging
   terraform workspace new prod
   ```

4. **Backup State Regularly**
   ```bash
   aws s3 cp s3://my-terraform-state/terraform.tfstate ./backup/
   ```

## Security Best Practices

### Secrets Management

**Never commit secrets:**
```gitignore
# .gitignore
*.tfvars
*.auto.tfvars
```

**Use environment variables:**
```bash
export TF_VAR_api_key="secret-value"
terraform apply
```

**Or use secret management:**
```hcl
data "aws_secretsmanager_secret_version" "api_key" {
  secret_id = "octopus/api-key"
}

locals {
  api_key = data.aws_secretsmanager_secret_version.api_key.secret_string
}
```

### IAM Best Practices

**Principle of Least Privilege:**
```hcl
resource "aws_iam_role_policy" "worker" {
  policy = jsonencode({
    Statement = [{
      Effect   = "Allow"
      Action   = ["sts:AssumeRole"]  # Only what's needed
      Resource = var.oidc_role_arn
    }]
  })
}
```

**Use IAM Roles (not keys):**
```hcl
# Good: IRSA
resource "kubernetes_service_account" "worker" {
  metadata {
    annotations = {
      "eks.amazonaws.com/role-arn" = aws_iam_role.worker.arn
    }
  }
}

# Avoid: Access keys in environment
```

## Tagging Strategy

### Consistent Tagging

```hcl
locals {
  common_tags = {
    Project     = "octopus-workers"
    Environment = var.environment
    ManagedBy   = "Terraform"
    Owner       = var.owner_email
    CostCenter  = var.cost_center
  }
}

resource "aws_efs_file_system" "octopus_workers" {
  tags = merge(local.common_tags, {
    Name = "octopus-workers-efs"
  })
}
```

### Tag Benefits
- Cost allocation
- Resource identification
- Automation
- Compliance
- Ownership tracking

## Module Best Practices

### When to Use Modules

**Use modules for:**
- Reusable components
- Standard patterns
- Multiple environments
- Complex abstractions

**Example module structure:**
```
modules/
└── octopus-worker/
    ├── main.tf
    ├── variables.tf
    ├── outputs.tf
    ├── versions.tf
    └── README.md
```

### Module Usage

```hcl
module "dev_workers" {
  source = "./modules/octopus-worker"
  
  environment        = "dev"
  worker_count       = 2
  eks_cluster_name   = "dev-cluster"
}

module "prod_workers" {
  source = "./modules/octopus-worker"
  
  environment        = "prod"
  worker_count       = 4
  eks_cluster_name   = "prod-cluster"
}
```

## Testing Strategy

### Pre-Deployment Testing

```bash
# 1. Format check
terraform fmt -check -recursive

# 2. Validation
terraform validate

# 3. Plan review
terraform plan -out=tfplan

# 4. Security scan (optional)
tfsec .
checkov -d .
```

### Makefile Automation

```makefile
test: validate
	terraform fmt -check -recursive
	@echo "Tests passed!"
```

### Use Workspaces

```bash
# Test in dev workspace first
terraform workspace new dev
terraform apply -var-file=terraform.dev.tfvars

# Then promote to prod
terraform workspace new prod
terraform apply -var-file=terraform.prod.tfvars
```

## Documentation Standards

### Inline Comments

**Good:**
```hcl
# Allow worker pods to assume the Octopus deployment role
resource "aws_iam_policy" "worker_assume_role" {
  name = "OctopusWorkerAssumeRole"
  # Policy allows assuming only the specific ECS deployment role
  policy = jsonencode({ ... })
}
```

**Avoid:**
```hcl
# IAM policy
resource "aws_iam_policy" "policy" { ... }
```

### Resource Documentation

**Add descriptions:**
```hcl
resource "aws_efs_file_system" "octopus_workers" {
  # Performance mode affects IOPS limits
  # generalPurpose: 7,000 IOPS
  # maxIO: 500,000+ IOPS (higher latency)
  performance_mode = var.efs_performance_mode
}
```

### Maintain README

**Include:**
- Quick start guide
- Prerequisites
- Configuration examples
- Common operations
- Troubleshooting

## Version Control

### Git Best Practices

**Commit messages:**
```
feat: add automatic EFS creation
fix: correct StorageClass server address
docs: update migration guide
refactor: separate provider configuration
```

**Branch strategy:**
```
main/master  - Production-ready code
develop      - Integration branch
feature/*    - Feature branches
hotfix/*     - Emergency fixes
```

### .gitignore Essentials

```gitignore
# Terraform
.terraform/
*.tfstate
*.tfstate.*
.terraform.lock.hcl

# Secrets
*.tfvars
*.auto.tfvars
!terraform.tfvars.example

# IDE
.vscode/
.idea/

# OS
.DS_Store
```

## Performance Optimization

### Reduce API Calls

**Use data sources efficiently:**
```hcl
# Good: Single data source
data "aws_vpc" "selected" {
  id = var.vpc_id
}

# Avoid: Multiple redundant calls
```

### Parallel Execution

```bash
# Enable parallelism (default: 10)
terraform apply -parallelism=20
```

### Use `depends_on` Sparingly

```hcl
# Only use when necessary (implicit dependencies are better)
resource "aws_efs_mount_target" "octopus_workers" {
  # Implicit dependency on file_system_id
  file_system_id = aws_efs_file_system.octopus_workers.id
  
  # Explicit dependency only when needed
  depends_on = [aws_security_group.efs]
}
```

## Cost Optimization

### Tag for Cost Allocation

```hcl
default_tags {
  tags = {
    CostCenter  = var.cost_center
    Project     = var.project_name
    Environment = var.environment
  }
}
```

### Use Appropriate Resource Sizes

```hcl
# EFS: Use lifecycle for cost savings
enable_efs_lifecycle_policy = true

# EKS: Use Auto Mode for automatic optimization
cluster_compute_config = {
  enabled = true
}
```

### Monitor with Infracost

```bash
# Estimate costs before applying
infracost breakdown --path .
```

## Troubleshooting

### Common Issues

**State Lock:**
```bash
# Force unlock (use carefully!)
terraform force-unlock <lock-id>
```

**State Drift:**
```bash
# Refresh state
terraform refresh -var-file=terraform.tfvars
```

**Provider Cache:**
```bash
# Clear and reinitialize
rm -rf .terraform .terraform.lock.hcl
terraform init -upgrade
```

## Continuous Integration

### CI/CD Pipeline Example

```yaml
# .github/workflows/terraform.yml
name: Terraform

on:
  pull_request:
    branches: [main]

jobs:
  terraform:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3
      - uses: hashicorp/setup-terraform@v2
      - name: Terraform Format
        run: terraform fmt -check -recursive
      - name: Terraform Validate
        run: terraform validate
      - name: Terraform Plan
        run: terraform plan
```

## Resources

- [Terraform Best Practices](https://www.terraform-best-practices.com/)
- [Terraform Style Guide](https://www.terraform.io/docs/language/syntax/style.html)
- [AWS Provider Best Practices](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/guides/aws-best-practices)
- [Terraform Security](https://www.terraform.io/docs/cloud/guides/recommended-practices/index.html)

## Checklist

### Before Committing

- [ ] Run `terraform fmt`
- [ ] Run `terraform validate`
- [ ] Update documentation
- [ ] Remove sensitive data
- [ ] Test in non-production
- [ ] Update CHANGELOG.md

### Before Deploying

- [ ] Review `terraform plan` output
- [ ] Check cost estimates
- [ ] Backup state file
- [ ] Verify credentials
- [ ] Have rollback plan
- [ ] Monitor after deployment

### Before Publishing

- [ ] Remove all secrets
- [ ] Update version numbers
- [ ] Tag release
- [ ] Update documentation
- [ ] Test from clean clone