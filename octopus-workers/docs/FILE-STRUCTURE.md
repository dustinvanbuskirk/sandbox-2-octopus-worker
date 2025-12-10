# Terraform File Structure Guide

This document explains the organization of Terraform files in this project and what each file contains.

## Overview

The project follows Terraform best practices by separating concerns into dedicated files. This makes the codebase more maintainable, easier to understand, and simpler to modify.

## File Structure

```
octopus-workers/
├── README.md                      # Quick start guide
├── .gitignore                     # Files to exclude from version control
├── Makefile                       # Common automation tasks
├── CHANGELOG.md                   # Version history
│
├── versions.tf                    # Terraform and provider version constraints
├── providers.tf                   # Provider configurations
├── variables.tf                   # Resource-specific input variables
├── variables-common.tf            # Common variables (environment, tags, etc.)
├── outputs.tf                     # All output definitions
├── octopus-worker.tf              # Main resource definitions (EKS, EFS, etc.)
│
├── terraform.tfvars.example       # Example configuration (copy to terraform.tfvars)
├── kubeconfig.tpl                 # Kubeconfig template (token auth)
├── kubeconfig-aws.tpl             # Kubeconfig template (AWS auth)
├── nfs-sc.yaml                    # StorageClass reference/documentation
│
└── docs/                          # Additional documentation
    ├── OCTOPUS-WORKER-SETUP.md
    ├── EFS-CONFIGURATION-GUIDE.md
    ├── NFS-QUICK-REFERENCE.md
    └── TERRAFORM-BEST-PRACTICES.md
```

## Core Terraform Files

### versions.tf
**Purpose:** Defines required Terraform version and provider versions

**Contains:**
- Minimum Terraform version requirement
- Provider source and version constraints
- Optional backend configuration (S3, Terraform Cloud)

**Why separate:** Version constraints should be clearly visible and easy to update

**Example:**
```hcl
terraform {
  required_version = ">= 1.0"
  
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}
```

### providers.tf
**Purpose:** Configures provider authentication and settings

**Contains:**
- AWS provider configuration (region, default tags)
- Octopus Deploy provider configuration
- Kubernetes provider configuration (dynamic)
- Helm provider configuration (dynamic)

**Why separate:** Provider configs are global settings, separate from resources

**Note:** The Kubernetes and Helm providers are dynamically configured based on the EKS cluster being created or used.

### variables.tf
**Purpose:** Defines resource-specific input variables

**Contains:**
- AWS configuration (region, account ID)
- EKS cluster settings
- VPC and networking
- IAM roles
- Octopus Deploy settings
- EFS configuration
- NFS settings
- StorageClass configuration

**Why separate:** All variable definitions in one place for easy reference

**Structure:**
- Each variable has a description
- Type constraints
- Default values where appropriate
- Validation rules where needed

### variables-common.tf
**Purpose:** Defines common variables used across resources

**Contains:**
- `environment` - Environment name (dev, staging, prod)
- `owner_email` - Owner/team email
- `project_name` - Project name for tagging
- `cost_center` - Cost center code
- `tags` - Additional custom tags
- `common_tags` local - Merged common tags
- `name_prefix` local - Consistent naming prefix

**Why separate:** Common organizational variables separate from resource-specific ones

### octopus-worker.tf
**Purpose:** Main resource definitions

**Contains:**
- Data sources (Octopus spaces, EKS cluster)
- Local variables (computed values)
- EKS Auto Mode cluster module
- IAM roles and policies
- EFS file system and mount targets
- Security groups
- Kubernetes resources (namespaces, service accounts)
- Octopus worker pool
- NFS CSI driver Helm release
- StorageClass resource
- Octopus worker Helm release

**Why this approach:** All resources in logical order, easy to navigate

**Organization:**
- Organized by resource type with section headers
- Related resources grouped together
- Dependencies clearly visible

### outputs.tf
**Purpose:** Defines all output values

**Contains:**
- EKS cluster outputs (name, endpoint, version, etc.)
- OIDC provider outputs (both EKS and Octopus)
- IAM trust policy outputs (complete and individual statements)
- IAM role outputs
- EFS outputs (file system ID, DNS name, etc.)
- Storage outputs (StorageClass name, etc.)
- Octopus Deploy outputs (worker pool ID, etc.)
- Verification command outputs
- Kubeconfig output (sensitive)
- Summary output (formatted)

**Why separate:** Outputs are the interface to other modules/users, separate from logic

**Benefits:**
- Easy to find what values are available
- Clear descriptions of each output
- Organized by category

## Configuration Files

### terraform.tfvars.example
**Purpose:** Example configuration with all variables

**Contains:**
- Example values for all variables
- Comments explaining each variable
- Multiple scenario examples
- Configuration patterns

**Usage:**
```bash
cp terraform.tfvars.example terraform.tfvars
vim terraform.tfvars  # Edit with your values
```

**Why example file:** Actual `terraform.tfvars` contains secrets and is in `.gitignore`

### nfs-sc.yaml
**Purpose:** Reference documentation for StorageClass

**Contains:**
- Example StorageClass YAML (with comments)
- Parameter explanations
- Mount options reference
- Example PVC and Pod (commented out)

**Note:** This is reference only - the actual StorageClass is created by Terraform in `octopus-worker.tf`

## Template Files

### kubeconfig.tpl
**Purpose:** Template for generating kubeconfig with cluster admin token

**Contains:**
- Kubeconfig structure
- Template variables (cluster_name, cluster_endpoint, cluster_ca, token)
- User authentication using service account token

**Why template:** Allows dynamic generation of kubeconfig files

### kubeconfig-aws.tpl
**Purpose:** Template for generating kubeconfig with AWS CLI authentication

**Contains:**
- Kubeconfig structure
- Template variables (cluster_name, cluster_endpoint, cluster_ca, aws_region)
- User authentication using AWS CLI

**Why separate:** Provides alternative authentication method that auto-refreshes tokens

## Automation Files

### Makefile
**Purpose:** Common operations automation

**Provides commands for:**
- `make init` - Initialize Terraform
- `make plan` - Generate execution plan
- `make apply` - Apply changes
- `make destroy` - Destroy resources
- `make validate` - Validate configuration
- `make fmt` - Format code
- `make verify` - Verify deployment
- Many more...

**Why Makefile:** Consistent commands across team, documented workflows

### .gitignore
**Purpose:** Files to exclude from version control

**Excludes:**
- State files (*.tfstate)
- Sensitive files (*.tfvars)
- Terraform cache (.terraform/)
- IDE files (.vscode/, .idea/)
- OS files (.DS_Store)
- Certificates and keys
- Kubeconfig files

**Critical:** Prevents accidentally committing secrets

## Documentation Files

### README.md
**Purpose:** Quick start and overview

**Contains:**
- Feature highlights
- Quick start commands
- File structure overview
- Usage scenarios
- Verification steps
- Common operations
- Trust policy configuration

### CHANGELOG.md
**Purpose:** Version history and release notes

**Contains:**
- Version releases with dates
- Added features
- Changed functionality
- Deprecated features
- Breaking changes
- Migration instructions

### docs/OCTOPUS-WORKER-SETUP.md
**Purpose:** Comprehensive setup guide

**Contains:**
- Detailed explanation of all components
- Step-by-step setup instructions
- Configuration scenarios
- OIDC provider configuration
- Troubleshooting guide
- Advanced configurations

### docs/EFS-CONFIGURATION-GUIDE.md
**Purpose:** EFS deep dive

**Contains:**
- EFS features and benefits
- Performance mode explanations
- Throughput mode comparisons
- Lifecycle policy configuration
- Cost optimization strategies
- Sizing and capacity planning

### docs/NFS-QUICK-REFERENCE.md
**Purpose:** Quick command reference

**Contains:**
- Common NFS commands
- StorageClass examples
- Troubleshooting steps
- Performance tuning
- Integration examples

### docs/TERRAFORM-BEST-PRACTICES.md
**Purpose:** Best practices guide

**Contains:**
- File organization patterns
- Variable management
- Output management
- Security best practices
- Testing strategies
- Version control guidelines

## How the Files Work Together

### Initialization Flow

1. **versions.tf** - Terraform reads version constraints
2. **providers.tf** - Providers are initialized
3. **variables*.tf** - Variable definitions loaded
4. **terraform.tfvars** - Variable values loaded
5. **octopus-worker.tf** - Resources planned/applied
6. **outputs.tf** - Outputs calculated and displayed

### Variable Flow

```
terraform.tfvars (values)
         ↓
variables.tf (definitions)
         ↓
octopus-worker.tf (usage)
         ↓
outputs.tf (expose results)
```

### Provider Configuration

```
versions.tf (declare providers)
         ↓
providers.tf (configure providers)
         ↓
octopus-worker.tf (use providers)
```

## File Naming Conventions

- `*.tf` - Terraform configuration files
- `*.tfvars` - Variable value files (ignored by git)
- `*.tfvars.example` - Example variable files (committed)
- `*.tpl` - Template files
- `*.md` - Markdown documentation
- `Makefile` - GNU Make automation (no extension)

## Best Practices Applied

### ✅ Single Responsibility
Each file has a clear, single purpose

### ✅ Separation of Concerns
Configuration, resources, outputs are separated

### ✅ DRY (Don't Repeat Yourself)
Common variables and locals prevent duplication

### ✅ Self-Documenting
Clear file names, section headers, comments

### ✅ Secure by Default
Sensitive files excluded from version control

### ✅ Easy to Navigate
Logical organization, consistent structure

### ✅ Team-Friendly
Clear structure makes collaboration easier

## When to Modify Each File

| File | Modify When... |
|------|----------------|
| `versions.tf` | Updating Terraform or provider versions |
| `providers.tf` | Changing provider configuration or authentication |
| `variables.tf` | Adding/removing resource-specific variables |
| `variables-common.tf` | Adding/removing common organizational variables |
| `octopus-worker.tf` | Adding/removing/modifying resources |
| `outputs.tf` | Adding/removing output values |
| `terraform.tfvars` | Changing configuration values |
| `*.tpl` | Modifying kubeconfig template structure |
| `Makefile` | Adding new automation commands |
| `.gitignore` | Excluding additional file types |

## Common Operations

### Adding a New Resource

1. Define variables in `variables.tf`
2. Add resource to `octopus-worker.tf`
3. Add outputs to `outputs.tf`
4. Update `terraform.tfvars.example`
5. Test with `make plan`

### Changing Configuration

1. Update values in `terraform.tfvars`
2. Run `make plan` to preview changes
3. Run `make apply` to apply

### Updating Provider Versions

1. Update version in `versions.tf`
2. Run `make init` to upgrade
3. Run `make plan` to check compatibility

## Tips for Maintenance

### Keep Files Organized
- Use section headers (`# ===...`)
- Group related resources
- Maintain consistent formatting

### Document Changes
- Update CHANGELOG.md
- Add comments for complex logic
- Update relevant documentation

### Use Version Control
- Commit logical units
- Write clear commit messages
- Tag releases

### Test Before Merging
- Run `make validate`
- Run `make fmt`
- Test in non-production first

## References

- [Terraform Style Guide](https://www.terraform.io/docs/language/syntax/style.html)
- [Terraform Best Practices](https://www.terraform-best-practices.com/)
- [TERRAFORM-BEST-PRACTICES.md](TERRAFORM-BEST-PRACTICES.md)