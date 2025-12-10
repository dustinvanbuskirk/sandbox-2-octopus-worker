# AWS EFS Configuration Guide for Octopus Workers

## Overview

This guide explains how the automatic EFS creation works in the Octopus Worker setup and how to configure it for different use cases.

## What Gets Created

When `create_efs = true`, Terraform automatically provisions:

### 1. EFS File System
```hcl
resource "aws_efs_file_system" "octopus_workers" {
  creation_token   = "octopus-workers-efs"
  performance_mode = "generalPurpose"  # or "maxIO"
  throughput_mode  = "elastic"         # scales automatically
  encrypted        = true              # always encrypted
}
```

**Features:**
- Encryption at rest with AWS-managed keys
- Elastic throughput (scales from 1 MiB/s to 10 GiB/s)
- Lifecycle management for cost optimization
- Automatic backups (if enabled in AWS)

### 2. Mount Targets (One Per Subnet)
```hcl
resource "aws_efs_mount_target" "octopus_workers" {
  for_each        = toset(var.subnet_ids)
  file_system_id  = aws_efs_file_system.octopus_workers.id
  subnet_id       = each.value
  security_groups = [aws_security_group.efs.id]
}
```

**Benefits:**
- High availability across multiple AZs
- Automatic failover if an AZ goes down
- Load balancing across mount targets
- Each subnet gets its own mount target

### 3. Security Group
```hcl
resource "aws_security_group" "efs" {
  name_prefix = "octopus-workers-efs-"
  vpc_id      = var.vpc_id

  ingress {
    from_port   = 2049
    to_port     = 2049
    protocol    = "tcp"
    cidr_blocks = [vpc_cidr]  # Allows all VPC traffic
  }
}
```

**Security:**
- Allows NFS traffic (port 2049) only from VPC
- No internet access
- Follows principle of least privilege

### 4. EFS Access Point
```hcl
resource "aws_efs_access_point" "octopus_workers" {
  file_system_id = aws_efs_file_system.octopus_workers.id
  
  posix_user {
    gid = 1000
    uid = 1000
  }
  
  root_directory {
    path = "/octopus-workers"
    creation_info {
      owner_gid   = 1000
      owner_uid   = 1000
      permissions = "755"
    }
  }
}
```

**Purpose:**
- Dedicated directory for Octopus workers
- Pre-configured permissions
- Better isolation from other workloads

### 5. Lifecycle Policy
```hcl
lifecycle_policy {
  transition_to_ia = "AFTER_30_DAYS"
}

lifecycle_policy {
  transition_to_primary_storage_class = "AFTER_1_ACCESS"
}
```

**Cost Savings:**
- Files not accessed for 30 days move to IA (92% cheaper)
- Automatically move back on first access
- Typical savings: 50-70% on storage costs

## Configuration Options

### Basic Setup (Recommended)

```hcl
# Minimal configuration - uses all defaults
create_efs             = true
install_nfs_csi_driver = true
```

**Gets you:**
- General Purpose performance (7,000 IOPS)
- Elastic throughput (scales 1 MiB/s - 10 GiB/s)
- Lifecycle management (IA after 30 days)
- Encrypted storage
- High availability across all subnets

### High-Performance Configuration

```hcl
create_efs           = true
efs_performance_mode = "maxIO"  # Up to 500k+ IOPS
efs_throughput_mode  = "provisioned"
efs_provisioned_throughput_in_mibps = 200  # 200 MiB/s guaranteed

# Optional: Keep files in standard storage longer
enable_efs_lifecycle_policy = false  # Disable lifecycle
```

**Use for:**
- Thousands of concurrent workers
- Intensive file operations
- Applications requiring guaranteed throughput
- Workloads with many small files

**Trade-offs:**
- Higher cost ($0.30/GB-month, no IA savings)
- Provisioned throughput has additional charges
- May be overkill for typical deployments

### Cost-Optimized Configuration

```hcl
create_efs                  = true
efs_performance_mode        = "generalPurpose"
efs_throughput_mode         = "bursting"  # Cheaper than elastic
enable_efs_lifecycle_policy = true
efs_transition_to_ia        = "AFTER_7_DAYS"  # Aggressive IA transition

# Bursting mode: 50 MiB/s per TiB stored
# Good for predictable, lower-throughput workloads
```

**Use for:**
- Dev/test environments
- Infrequent deployments
- Budget-constrained projects
- Archive/backup storage

**Savings:**
- Files move to IA after 7 days (vs 30)
- Bursting mode has lower baseline cost
- Typical savings: 70-80% vs standard configuration

### Enterprise Configuration

```hcl
create_efs                  = true
efs_performance_mode        = "generalPurpose"
efs_throughput_mode         = "elastic"  # Scales automatically
enable_efs_lifecycle_policy = true
efs_transition_to_ia        = "AFTER_60_DAYS"  # Conservative transition

# For mission-critical workloads with unpredictable load
```

**Use for:**
- Production environments
- Variable workload patterns
- When performance is critical
- Unknown capacity requirements

## Performance Comparison

| Configuration | IOPS | Throughput | Cost/GB-month | Best For |
|--------------|------|------------|---------------|----------|
| **General Purpose + Elastic** | 7,000 | 1 MiB/s - 10 GiB/s | $0.30 (std) / $0.025 (IA) | Most workloads |
| **Max I/O + Elastic** | 500k+ | 1 MiB/s - 10 GiB/s | $0.30 (std) / $0.025 (IA) | Highly parallel |
| **General Purpose + Bursting** | 7,000 | 50 MiB/s per TiB | $0.30 (std) / $0.025 (IA) | Predictable load |
| **General Purpose + Provisioned** | 7,000 | Fixed (configurable) | $0.30 + throughput cost | Consistent needs |

## Lifecycle Management Deep Dive

### How It Works

1. **Monitoring**: EFS tracks last access time for each file
2. **Transition**: After configured period, files move to IA automatically
3. **Access**: First read/write moves file back to standard (within 24h)
4. **Transparency**: No changes needed in applications

### Transition Periods

```hcl
# Conservative (keep frequently accessed files in standard)
efs_transition_to_ia = "AFTER_90_DAYS"

# Balanced (default)
efs_transition_to_ia = "AFTER_30_DAYS"

# Aggressive (maximize savings)
efs_transition_to_ia = "AFTER_7_DAYS"
```

### Cost Analysis

**Scenario: 100 GB total, 20 GB accessed weekly**

Without lifecycle management:
- 100 GB × $0.30 = **$30/month**

With lifecycle (30 days):
- 20 GB standard × $0.30 = $6.00
- 80 GB IA × $0.025 = $2.00
- **Total: $8/month (73% savings)**

With aggressive lifecycle (7 days):
- 20 GB standard × $0.30 = $6.00
- 80 GB IA × $0.025 = $2.00
- **Total: $8/month (same, but less "hot" storage)**

## Sizing and Capacity Planning

### Storage Sizing

```bash
# Estimate storage needs
# Package cache: 10-50 GB (depends on packages)
# Build artifacts: 5-20 GB per project
# Logs: 1-5 GB
# Temp files: 5-10 GB

# Example total: 50-100 GB for typical deployment
```

### Throughput Requirements

**General Purpose + Elastic (Recommended):**
- Baseline: 1 MiB/s
- Bursts: Up to 10 GiB/s automatically
- No planning needed
- Scales with demand

**Bursting Mode:**
- 50 MiB/s per TiB stored
- Burst credits accumulate
- Good for: 50 GB = 2.5 MiB/s baseline

**Provisioned Mode:**
- Set fixed throughput
- Good for: Known, consistent needs
- Example: 200 MiB/s for 100 concurrent workers

## Security Best Practices

### Network Security

```hcl
# Restrict to specific EKS node security group (more secure)
resource "aws_security_group" "efs" {
  ingress {
    from_port       = 2049
    to_port         = 2049
    protocol        = "tcp"
    security_groups = [eks_node_security_group_id]  # Only EKS nodes
  }
}
```

### Encryption

```hcl
# Encryption at rest (always enabled)
resource "aws_efs_file_system" "octopus_workers" {
  encrypted = true
  
  # Optional: Use custom KMS key
  kms_key_id = aws_kms_key.efs.arn
}
```

### Access Points for Isolation

```hcl
# Create separate access points per environment
resource "aws_efs_access_point" "prod_workers" {
  file_system_id = aws_efs_file_system.main.id
  root_directory {
    path = "/prod"
  }
}

resource "aws_efs_access_point" "dev_workers" {
  file_system_id = aws_efs_file_system.main.id
  root_directory {
    path = "/dev"
  }
}
```

## Monitoring and Metrics

### CloudWatch Metrics

```bash
# Storage used
aws cloudwatch get-metric-statistics \
  --namespace AWS/EFS \
  --metric-name StorageBytes \
  --dimensions Name=FileSystemId,Value=$EFS_ID Name=StorageClass,Value=Total \
  --start-time $(date -u -d '1 day ago' +%Y-%m-%dT%H:%M:%S) \
  --end-time $(date -u +%Y-%m-%dT%H:%M:%S) \
  --period 3600 \
  --statistics Average

# IA storage
aws cloudwatch get-metric-statistics \
  --namespace AWS/EFS \
  --metric-name StorageBytes \
  --dimensions Name=FileSystemId,Value=$EFS_ID Name=StorageClass,Value=InfrequentAccess \
  --period 3600 \
  --statistics Average

# Throughput
aws cloudwatch get-metric-statistics \
  --namespace AWS/EFS \
  --metric-name TotalIOBytes \
  --dimensions Name=FileSystemId,Value=$EFS_ID \
  --period 300 \
  --statistics Sum
```

### Key Metrics to Monitor

1. **Storage Bytes** - Total storage used
2. **IA Storage Bytes** - Storage in Infrequent Access
3. **Client Connections** - Active connections
4. **Data Read/Write IOBytes** - Throughput usage
5. **Burst Credit Balance** - For bursting mode

## Troubleshooting

### Mount Target Creation Fails

```bash
# Check subnet has available IP addresses
aws ec2 describe-subnets --subnet-ids $SUBNET_ID \
  --query 'Subnets[0].AvailableIpAddressCount'

# Should be > 0

# Check no existing mount target in subnet
aws efs describe-mount-targets --file-system-id $EFS_ID
```

**Solution:**
- Use different subnet with available IPs
- Remove old mount targets if reusing subnets
- Ensure one mount target per AZ

### Slow Performance

```bash
# Check throughput mode
aws efs describe-file-systems --file-system-id $EFS_ID \
  --query 'FileSystems[0].ThroughputMode'

# Check burst credit balance (for bursting mode)
aws cloudwatch get-metric-statistics \
  --namespace AWS/EFS \
  --metric-name BurstCreditBalance \
  --dimensions Name=FileSystemId,Value=$EFS_ID \
  --period 300 \
  --statistics Average
```

**Solutions:**
- Switch to elastic throughput
- Increase storage size (for bursting mode)
- Use provisioned throughput
- Check network latency between pods and mount targets

### High Costs

```bash
# Check storage class distribution
aws efs describe-file-systems --file-system-id $EFS_ID \
  --query 'FileSystems[0].SizeInBytes'

# Enable lifecycle if not already
aws efs put-lifecycle-configuration \
  --file-system-id $EFS_ID \
  --lifecycle-policies TransitionToIA=AFTER_30_DAYS
```

**Cost Reduction:**
- Enable lifecycle management
- Use more aggressive transition (7 days)
- Clean up old/unused files
- Monitor and remove duplicate data

### Access Denied Errors

```bash
# Check security group allows NFS
aws ec2 describe-security-groups --group-ids $SG_ID

# Check mount target security groups
aws efs describe-mount-targets --file-system-id $EFS_ID \
  --query 'MountTargets[*].SecurityGroups'

# Check pod can reach mount target
kubectl run -it nfs-test --image=busybox --rm --restart=Never -- sh
# Inside pod: ping <mount-target-ip>
```

## Advanced Use Cases

### Multiple EFS File Systems

```hcl
# Fast storage for active builds
resource "aws_efs_file_system" "fast" {
  performance_mode = "maxIO"
  throughput_mode  = "elastic"
  
  lifecycle_policy {
    transition_to_ia = "AFTER_7_DAYS"
  }
}

# Cheap storage for archives
resource "aws_efs_file_system" "archive" {
  performance_mode = "generalPurpose"
  throughput_mode  = "bursting"
  
  lifecycle_policy {
    transition_to_ia = "AFTER_7_DAYS"
  }
}
```

### Cross-Region Replication

```hcl
# Enable replication for DR
resource "aws_efs_replication_configuration" "example" {
  source_file_system_id = aws_efs_file_system.octopus_workers.id

  destination {
    region             = "us-west-2"
    file_system_id     = aws_efs_file_system.dr.id
  }
}
```

### Backup Strategy

```hcl
# AWS Backup for EFS
resource "aws_backup_plan" "efs" {
  name = "efs-backup-plan"

  rule {
    rule_name         = "daily_backup"
    target_vault_name = aws_backup_vault.main.name
    schedule          = "cron(0 2 * * ? *)"  # 2 AM daily

    lifecycle {
      delete_after = 30  # Keep for 30 days
    }
  }
}
```

## Migration from Existing EFS

If you have an existing EFS:

```hcl
# Don't create new EFS
create_efs = false

# Use existing EFS DNS
nfs_server = "fs-existing123.efs.us-east-1.amazonaws.com"
nfs_share_path = "/"

# Or import existing EFS
# terraform import aws_efs_file_system.octopus_workers fs-existing123
```

## References

- [AWS EFS Documentation](https://docs.aws.amazon.com/efs/)
- [EFS Performance](https://docs.aws.amazon.com/efs/latest/ug/performance.html)
- [EFS Pricing](https://aws.amazon.com/efs/pricing/)
- [EFS Best Practices](https://docs.aws.amazon.com/efs/latest/ug/best-practices.html)
- [EFS Lifecycle Management](https://docs.aws.amazon.com/efs/latest/ug/lifecycle-management-efs.html)