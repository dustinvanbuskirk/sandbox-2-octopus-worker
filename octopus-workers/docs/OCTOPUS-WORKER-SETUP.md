# Octopus Deploy EKS Auto Mode Worker Setup

This Terraform configuration automates the complete setup of Octopus Deploy workers on **EKS Auto Mode** with AWS OIDC authentication and **NFS CSI driver** for shared persistent storage.

## What is EKS Auto Mode?

EKS Auto Mode is a fully managed Kubernetes option that automatically handles:
- ✅ **Node provisioning** - No need to configure instance types or node groups
- ✅ **Automatic scaling** - Scales up when pods need resources, scales to zero when idle
- ✅ **Node patching** - AWS manages OS updates and security patches
- ✅ **Cost optimization** - Intelligent node consolidation and right-sizing
- ✅ **Network configuration** - Load balancers and networking handled automatically

**You don't manage nodes at all** - just deploy pods and Auto Mode handles the rest!

## What's New in This Version

### 🆕 Official Octopus Deploy Provider (v1.5+)
- Using official `OctopusDeploy/octopusdeploy` provider
- Production-ready with comprehensive resource coverage
- Improved stability and resource management
- Better error handling and validation

### 🆕 NFS CSI Driver Support
- Automated installation of NFS CSI driver for shared persistent storage
- **Automatic AWS EFS creation** with optimal configuration
- Support for existing NFS servers (EFS or traditional NFS)
- Automatic StorageClass creation for easy PVC provisioning
- Configurable EFS performance and lifecycle policies
- Perfect for shared worker caches, artifacts, and logs

### 🆕 Smart Worker Pool Management
- Automatically detects if worker pool already exists
- Creates pool only if needed (controlled by `create_worker_pool` flag)
- Prevents errors when pool already exists
- Uses existing pool ID if found

### 🆕 Dual OIDC Provider Support
- Configures both Octopus and EKS OIDC providers
- Generates complete trust policy for ECS deployment role
- Outputs show both OIDC provider configurations
- Verification commands for both providers

## What This Creates

### AWS Resources
- **EKS Auto Mode Cluster** (optional) - Fully managed Kubernetes with auto-scaling
- **EFS File System** (optional) - Fully managed NFS storage with automatic lifecycle management
- **EFS Mount Targets** (optional) - One per subnet for high availability
- **EFS Security Group** (optional) - Automatically configured for EKS node access
- **EFS Access Point** (optional) - Dedicated directory for worker isolation
- **IAM Role for Octopus** - Role that Octopus assumes for ECS operations
- **IAM Role for Worker SA** (optional) - Role attached to worker pods (IRSA)
- **IAM Policies** - Permissions for ECS/ELB operations

### Kubernetes Resources
- **Namespace**: `octopus-workers`
- **Service Account**: `octopus-worker` (with IAM role annotation)
- **Service Account**: `cluster-admin-sa` (for debugging/troubleshooting)
- **NFS CSI Driver**: Installed via Helm (v4.12.1) in `kube-system` namespace
- **StorageClass**: NFS storage class for persistent volumes (set as default)
- **Helm Release**: Octopus worker deployment (2 replicas by default)
- **Kubeconfig Files**: Two local kubeconfig files for cluster access

### Octopus Resources
- **Worker Pool**: EKS Auto Mode worker pool (creates only if doesn't exist)
- **Workers**: Named after cluster (e.g., `octopus-workers-0`, `octopus-workers-1`)

## Key Benefits

1. **No Node Management** - Auto Mode provisions nodes automatically when workers need them
2. **Cost Savings** - Scales to zero nodes when workers are idle
3. **Always Updated** - AWS handles node patching (max 21 day node lifetime)
4. **Simplified Config** - No instance types, scaling groups, or node configurations needed
5. **Production Ready** - AWS best practices built-in
6. **Shared Storage** - NFS CSI driver enables persistent storage across worker pods
7. **Smart Deployment** - Detects existing resources and avoids conflicts
8. **Automatic EFS** - Creates and configures AWS EFS with optimal settings
9. **Dual OIDC Support** - Configures both Octopus and EKS OIDC providers

## Quick Start

```bash
# 1. Configure your values
cp terraform.tfvars.example terraform.tfvars
vim terraform.tfvars

# 2. Initialize and apply
terraform init
terraform apply -var-file=terraform.tfvars

# 3. Get the trust policy for your ECS deployment role
terraform output -raw complete_trust_policy_example | jq .

# 4. Update your ECS deployment role trust policy (CRITICAL)
# Copy the output from step 3 to AWS IAM Console or use:
aws iam update-assume-role-policy \
  --role-name YOUR_ECS_ROLE_NAME \
  --policy-document "$(terraform output -raw complete_trust_policy_example)"

# 5. Configure kubectl
aws eks update-kubeconfig --name octopus-workers --region us-east-1

# 6. Verify workers
kubectl get pods -n octopus-workers

# 7. Verify NFS CSI driver
kubectl get pods -n kube-system -l app=csi-nfs-controller
kubectl get csidrivers

# 8. Verify StorageClass (if created)
kubectl get storageclass nfs-csi-storageclass
```

## Configuration Scenarios

### Scenario 1: Complete New Setup with Auto Mode and NFS (Recommended)

```hcl
create_eks_cluster           = true
create_worker_pool           = true
install_nfs_csi_driver       = true
create_efs                   = true
create_nfs_storage_class     = true

# Provide your VPC/subnets
vpc_id     = "vpc-xxx"
subnet_ids = ["subnet-1", "subnet-2", "subnet-3"]

# Provide ECS deployment role ARN
oidc_role_arn = "arn:aws:iam::123456789012:role/ecsCodeDeployRole"
```

Creates: EKS Auto Mode cluster → EFS → NFS CSI driver → StorageClass → Worker Pool → Workers

### Scenario 2: Use Existing Cluster and Worker Pool

```hcl
create_eks_cluster     = false
eks_cluster_name       = "my-existing-cluster"
create_worker_pool     = false  # Use existing pool
install_nfs_csi_driver = true   # Still install NFS driver
create_efs             = true   # Create new EFS
```

### Scenario 3: Skip NFS CSI Driver

```hcl
create_eks_cluster     = true
install_nfs_csi_driver = false  # Don't install NFS driver
create_efs             = false  # Don't create EFS
create_worker_pool     = true
```

### Scenario 4: Install NFS CSI Driver but Manual StorageClass

```hcl
install_nfs_csi_driver   = true
create_efs               = true
create_nfs_storage_class = false  # Create StorageClass manually
```

## EKS Auto Mode vs Traditional EKS

| Feature | Traditional EKS | EKS Auto Mode |
|---------|----------------|---------------|
| Node Groups | Manual configuration required | Automatic |
| Instance Types | Must specify | Auto-selected |
| Scaling | Configure ASG/Karpenter | Automatic |
| Node Patching | Manual or custom automation | Automatic |
| Cost Optimization | Manual tuning | Automatic consolidation |
| Can Scale to Zero | No | Yes |
| Node Access (SSH/SSM) | Yes | No (security feature) |

**For Octopus workers, Auto Mode is perfect because:**
- Workers are intermittent workloads
- Can scale to zero between deployments
- No need to manage node capacity
- Lower operational overhead

## EFS Features and Benefits

### Automatic EFS Creation
When `create_efs = true`, Terraform automatically provisions:

1. **EFS File System**
   - Encrypted at rest
   - Elastic throughput mode (scales automatically)
   - General Purpose performance mode (7,000 IOPS)

2. **Mount Targets**
   - One per subnet for high availability
   - Automatic failover if AZ goes down
   - Load balanced across AZs

3. **Security Group**
   - Allows NFS traffic (port 2049) from VPC
   - Automatically attached to mount targets
   - Follows AWS security best practices

4. **Lifecycle Management**
   - Transitions infrequently accessed files to IA storage
   - Automatically moves back to standard on access
   - Saves up to 92% on storage costs

5. **Access Point** (optional)
   - Dedicated directory for Octopus workers
   - POSIX permissions pre-configured
   - Better isolation between workloads

### EFS Performance Modes

**General Purpose (Default)**
- Up to 7,000 file operations per second
- Lowest latency (sub-millisecond)
- Best for most workloads including worker caches

**Max I/O**
- Up to 500,000+ file operations per second
- Slightly higher latency
- Best for highly parallel workloads (thousands of workers)

### EFS Throughput Modes

**Elastic (Recommended)**
- Scales automatically based on workload
- Up to 10 GiB/s reads, 3 GiB/s writes
- No capacity planning needed
- Only pay for what you use

**Bursting**
- Throughput scales with storage size
- 50 MiB/s per TiB stored
- Burst credits for higher throughput
- Good for predictable workloads

**Provisioned**
- Fixed throughput independent of size
- For workloads needing consistent performance
- Higher cost

## Prerequisites

1. **AWS CLI** configured with admin permissions
2. **kubectl** installed
3. **helm** installed  
4. **Terraform** >= 1.0
5. **Octopus Cloud** instance
6. **API Key** from Octopus with permissions to create workers and accounts
7. **Existing VPC with subnets** - EKS Auto Mode and EFS need VPC/subnets
8. **Existing ECS deployment role** - Trust policy will be updated with both OIDC providers
9. **NFS Server** (optional) - Terraform can create EFS automatically, or use existing NFS

## Required AWS Permissions

Your Terraform execution role needs:

```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Action": [
      "eks:*",
      "ec2:DescribeVpcs",
      "ec2:DescribeSubnets",
      "ec2:DescribeAvailabilityZones",
      "ec2:CreateTags",
      "iam:*",
      "elasticloadbalancing:Describe*"
    ],
    "Resource": "*"
  }]
}
```

## OIDC Provider Configuration

This setup configures **two OIDC providers** for your ECS deployment role:

### 1. Octopus OIDC Provider
- **Purpose**: Allows Octopus to assume the ECS deployment role
- **Format**: `your-instance.octopus.app` (URL without https://)
- **Audience**: Same as the provider URL

### 2. EKS OIDC Provider
- **Purpose**: Allows worker pods to assume the ECS deployment role
- **Format**: `oidc.eks.REGION.amazonaws.com/id/CLUSTER_ID`
- **Audience**: `sts.amazonaws.com`

### Complete Trust Policy Example

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Federated": "arn:aws:iam::ACCOUNT_ID:oidc-provider/your-instance.octopus.app"
      },
      "Action": "sts:AssumeRoleWithWebIdentity",
      "Condition": {
        "StringEquals": {
          "your-instance.octopus.app:aud": "your-instance.octopus.app"
        },
        "StringLike": {
          "your-instance.octopus.app:sub": "*"
        }
      }
    },
    {
      "Effect": "Allow",
      "Principal": {
        "Federated": "arn:aws:iam::ACCOUNT_ID:oidc-provider/oidc.eks.us-east-1.amazonaws.com/id/CLUSTER_ID"
      },
      "Action": "sts:AssumeRoleWithWebIdentity",
      "Condition": {
        "StringEquals": {
          "oidc.eks.us-east-1.amazonaws.com/id/CLUSTER_ID:sub": "system:serviceaccount:octopus-workers:octopus-agent-scripts",
          "oidc.eks.us-east-1.amazonaws.com/id/CLUSTER_ID:aud": "sts.amazonaws.com"
        }
      }
    }
  ]
}
```

**Get your complete trust policy:**
```bash
terraform output -raw complete_trust_policy_example | jq .
```

## NFS CSI Driver Details

### What is NFS CSI Driver?

The NFS CSI (Container Storage Interface) driver allows Kubernetes to dynamically provision persistent volumes from NFS servers. This enables:

- **Shared Storage** - Multiple pods can read/write to the same volume
- **Persistent Data** - Data survives pod restarts and rescheduling
- **Worker Caches** - Share package caches, build artifacts, logs across workers
- **AWS EFS Integration** - Seamlessly use AWS EFS as backend storage

### How It Works

1. **Driver Installation** - Helm chart deploys CSI driver components
   - Controller pods manage provisioning/deprovisioning
   - Node pods handle mounting/unmounting on each node

2. **StorageClass Creation** - Defines how to provision volumes
   - Points to your NFS server (EFS DNS or IP)
   - Configures mount options and paths

3. **PVC Usage** - Applications request storage
   - Create PersistentVolumeClaim referencing the StorageClass
   - CSI driver automatically provisions the volume
   - Pod mounts the volume like any other storage

### Example PVC Using NFS

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: worker-cache
  namespace: octopus-workers
spec:
  accessModes:
    - ReadWriteMany  # Multiple pods can use it
  storageClassName: nfs-csi-storageclass
  resources:
    requests:
      storage: 10Gi
```

## Step-by-Step Setup

### 1. Create Configuration File

```bash
cp terraform.tfvars.example terraform.tfvars
```

### 2. Update Your Values

**Required values:**
- `aws_account_id` - Your AWS account ID
- `vpc_id` - Your VPC ID (must exist)
- `subnet_ids` - List of subnet IDs (minimum 2, recommended 3 in different AZs)
- `octopus_server_url` - Full URL (e.g., `https://your-instance.octopus.app`)
- `octopus_polling_url` - Polling URL (e.g., `https://polling.your-instance.octopus.app`)
- `octopus_api_key` - Your Octopus API key
- `oidc_role_arn` - ARN of ECS deployment role (trust policy will be updated)

**NFS Configuration (if using):**

**Option A: Automatic EFS Creation (Recommended)**
```hcl
install_nfs_csi_driver = true
create_efs             = true  # Creates EFS automatically
nfs_server             = ""    # Leave empty, auto-populated from EFS

# Optional: Customize EFS settings
efs_performance_mode = "generalPurpose"  # or "maxIO"
efs_throughput_mode  = "elastic"         # recommended
enable_efs_lifecycle_policy = true       # saves costs
efs_transition_to_ia = "AFTER_30_DAYS"

# StorageClass settings
create_nfs_storage_class     = true
nfs_storage_class_is_default = true  # Set as default StorageClass
```

**Option B: Use Existing EFS or NFS Server**
```hcl
install_nfs_csi_driver = true
create_efs             = false
nfs_server             = "fs-xxx.efs.us-east-1.amazonaws.com"  # Your EFS DNS
nfs_share_path         = "/"

# StorageClass settings
create_nfs_storage_class     = true
nfs_storage_class_is_default = true  # Set as default StorageClass
```

**Option C: No NFS Storage**
```hcl
install_nfs_csi_driver = false
create_efs             = false
```

**Worker Pool Configuration:**
- `octopus_worker_pool_name` - Name of the worker pool
- `create_worker_pool = true` - Create pool if it doesn't exist
- `create_worker_pool = false` - Use existing pool (must already exist)

### 3. Initialize Terraform

```bash
terraform init
```

### 4. Review and Apply

```bash
terraform plan -var-file=terraform.tfvars
terraform apply -var-file=terraform.tfvars
```

### 5. Update ECS Deployment Role Trust Policy (CRITICAL)

⚠️ **This step is required for workers to function!**

```bash
# Get the complete trust policy
terraform output -raw complete_trust_policy_example > trust-policy.json

# Get your role name from the ARN
ROLE_NAME=$(echo $OIDC_ROLE_ARN | awk -F'/' '{print $NF}')

# Update the trust policy
aws iam update-assume-role-policy \
  --role-name $ROLE_NAME \
  --policy-document file://trust-policy.json

# Or update via AWS Console:
# IAM → Roles → Your ECS Role → Trust relationships → Edit trust policy
# Paste the output from: terraform output -raw complete_trust_policy_example
```

### 6. Verify Setup

```bash
# Configure kubectl
aws eks update-kubeconfig --name octopus-workers --region us-east-1

# Check worker pods (should be running)
kubectl get pods -n octopus-workers

# Expected output:
# NAME                              READY   STATUS    RESTARTS   AGE
# octopus-worker-xxxxxxxxxx-xxxxx   1/1     Running   0          2m
# octopus-worker-xxxxxxxxxx-xxxxx   1/1     Running   0          2m

# Check NFS CSI driver (if installed)
kubectl get pods -n kube-system -l app=csi-nfs-controller

# Expected output:
# NAME                                  READY   STATUS    RESTARTS   AGE
# csi-nfs-controller-xxxxxxxxxx-xxxxx   4/4     Running   0          3m
# csi-nfs-controller-xxxxxxxxxx-xxxxx   4/4     Running   0          3m

# Check CSI drivers
kubectl get csidrivers

# Should include: nfs.csi.k8s.io

# Check StorageClass (if created)
kubectl get storageclass nfs-csi-storageclass

# Check nodes - Auto Mode will create them automatically
kubectl get nodes

# Verify OIDC providers
terraform output -raw verify_oidc_detailed

# Run full IRSA verification
terraform output -raw verify_irsa_connection | bash

# Check worker logs
kubectl logs -n octopus-workers -l app=tentacle --tail=50
```

### 7. Verify in Octopus UI

1. Go to Infrastructure → Workers
2. You should see 2 workers (based on replica count)
3. Status should be green (Healthy)
4. Pool should be "EKS Auto Mode Workers"
5. Worker names should be based on cluster name

### 8. Test NFS Storage (Optional)

Create a test PVC to verify NFS CSI driver:

```bash
kubectl apply -f - <<EOF
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: test-nfs-pvc
  namespace: octopus-workers
spec:
  accessModes:
    - ReadWriteMany
  storageClassName: nfs-csi-storageclass
  resources:
    requests:
      storage: 1Gi
EOF

# Check PVC status
kubectl get pvc -n octopus-workers test-nfs-pvc

# Should show Bound status

# Cleanup
kubectl delete pvc -n octopus-workers test-nfs-pvc
```

## Using NFS Storage in Octopus Workers

### Option 1: Modify Helm Values

Add persistent volume mounts to workers:

```hcl
# In octopus-worker.tf, add to helm_release:
set {
  name  = "persistence.enabled"
  value = "true"
}

set {
  name  = "persistence.storageClass"
  value = "nfs-csi-storageclass"
}

set {
  name  = "persistence.size"
  value = "10Gi"
}
```

### Option 2: Manual PVC for Shared Cache

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: octopus-worker-cache
  namespace: octopus-workers
spec:
  accessModes:
    - ReadWriteMany
  storageClassName: nfs-csi-storageclass
  resources:
    requests:
      storage: 20Gi
```

## Troubleshooting

### Worker Pool Already Exists Error

If you see an error about worker pool already existing:

```bash
# Option 1: Set create_worker_pool = false in tfvars
create_worker_pool = false

# Option 2: Import existing pool
terraform import octopusdeploy_static_worker_pool.eks[0] "WorkerPools-XXX"
```

### NFS CSI Driver Installation Fails

```bash
# Check driver pods
kubectl get pods -n kube-system -l app=csi-nfs-controller

# Check driver logs
kubectl logs -n kube-system -l app=csi-nfs-controller -c nfs

# Common issues:
# - Insufficient cluster permissions
# - Conflicting CSI drivers
# - Network connectivity to NFS server
```

### StorageClass Not Working

```bash
# Verify StorageClass exists
kubectl get storageclass nfs-csi-storageclass -o yaml

# Check NFS server accessibility
# From a test pod:
kubectl run -it --rm nfs-test --image=busybox --restart=Never -- sh
# Inside pod:
ping <nfs-server-ip>

# For EFS, ensure:
# - Security groups allow NFS traffic (port 2049)
# - Subnets have mount targets
# - VPC DNS is enabled
```

### EFS Creation or Access Issues

```bash
# Check if EFS was created
aws efs describe-file-systems --query 'FileSystems[?CreationToken==`octopus-workers-efs`]'

# Check mount targets
EFS_ID=$(terraform output -raw efs_file_system_id)
aws efs describe-mount-targets --file-system-id $EFS_ID

# Check mount target status (should be 'available')
aws efs describe-mount-targets --file-system-id $EFS_ID \
  --query 'MountTargets[*].[AvailabilityZoneName,LifeCycleState,IpAddress]' \
  --output table

# Check security group rules
SG_ID=$(aws efs describe-mount-targets --file-system-id $EFS_ID \
  --query 'MountTargets[0].Groups[0]' --output text)
aws ec2 describe-security-groups --group-ids $SG_ID

# Common issues:
# - Mount targets stuck in 'creating' state (wait 1-2 minutes)
# - Security group not allowing port 2049
# - Subnets in wrong AZs
# - VPC DNS resolution disabled
```

### Trust Policy Issues

```bash
# Verify both OIDC providers exist
terraform output -raw verify_oidc_detailed

# Check if ECS deployment role has both providers
ROLE_NAME=$(echo $OIDC_ROLE_ARN | awk -F'/' '{print $NF}')
aws iam get-role --role-name $ROLE_NAME \
  --query 'Role.AssumeRolePolicyDocument' | jq .

# Should show TWO Statement blocks:
# 1. Octopus OIDC provider
# 2. EKS OIDC provider

# If missing, update the trust policy:
terraform output -raw complete_trust_policy_example > trust-policy.json
aws iam update-assume-role-policy \
  --role-name $ROLE_NAME \
  --policy-document file://trust-policy.json
```

### PVC Stuck in Pending with EFS

```bash
# Check PVC events
kubectl describe pvc -n octopus-workers <pvc-name>

# Check CSI driver logs
kubectl logs -n kube-system -l app=csi-nfs-controller

# Common issues:
# - Incorrect NFS server address
# - Network/security group blocking NFS port
# - Invalid share path
# - NFS server down or unreachable
```

### No Nodes Visible After Cluster Creation

**This is normal with Auto Mode!** Nodes appear only when pods need compute resources.

### Workers Not Registering

```bash
# Check pod status
kubectl get pods -n octopus-workers

# Check pod logs
kubectl logs -n octopus-workers POD_NAME

# Common issues:
# - Incorrect API key
# - Wrong server URL
# - Worker pool doesn't exist (set create_worker_pool = true)
# - Network connectivity
# - Trust policy not updated with both OIDC providers
```

## Cost Optimization

### EKS Auto Mode with EFS Pricing

**Cluster Cost**: ~$0.10/hour = ~$73/month (same as regular EKS)

**Compute Cost**: Pay only for nodes that are running
- Auto Mode provisions nodes automatically
- Scales to **zero nodes** when no workloads
- Typical cost for 2 workers intermittently: **$10-30/month**

**EFS Storage Cost** (with lifecycle management enabled):
- Standard: $0.30/GB-month
- Infrequent Access (IA): $0.025/GB-month (92% savings!)
- With lifecycle policy, files automatically move to IA after 30 days
- Example: 50GB cache, 30% active = (15GB × $0.30) + (35GB × $0.025) = $5.38/month

**Total Cost Example**:
- EKS cluster: ~$73/month
- Compute (intermittent): ~$20/month
- EFS storage (50GB with lifecycle): ~$5-15/month
- **Total**: ~$98-108/month

**Why This Stack is Cost-Effective:**
- No over-provisioning
- Automatic node consolidation  
- Scales down to zero between deployments
- Shared storage eliminates duplicate caches
- EFS lifecycle management drastically reduces storage costs
- Elastic throughput - only pay for actual usage

## Cleanup

```bash
# Remove workers first
helm uninstall octopus-worker -n octopus-workers

# Remove NFS CSI driver (if installed)
helm uninstall csi-driver-nfs -n kube-system

# Destroy infrastructure
terraform destroy -var-file=terraform.tfvars
```

**Note**: Manually delete the worker pool in Octopus UI if needed.

## Using Different NFS Servers

### AWS EFS (Recommended for AWS)

```hcl
# Automatic creation (recommended)
create_efs = true
nfs_server = ""  # Auto-populated

# Or use existing EFS
create_efs = false
nfs_server = "fs-12345678.efs.us-east-1.amazonaws.com"
nfs_share_path = "/"
```

**Benefits:**
- Fully managed
- Automatic scaling
- Multi-AZ availability
- Integrated with AWS

### Traditional NFS Server

```hcl
nfs_server     = "192.168.1.100"  # Or nfs.example.com
nfs_share_path = "/exports/octopus"
```

**Requirements:**
- Network connectivity from EKS nodes
- NFS exports properly configured
- Security groups allow NFS traffic (port 2049)

### Azure Files (via NFS)

```hcl
nfs_server     = "mystorageaccount.file.core.windows.net"
nfs_share_path = "/myshare"
```

## Advanced Configuration

### Multiple Storage Classes

Create additional storage classes for different NFS servers:

```bash
kubectl apply -f - <<EOF
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: nfs-fast-storage
provisioner: nfs.csi.k8s.io
parameters:
  server: fast-nfs.example.com
  path: /fast
reclaimPolicy: Retain
volumeBindingMode: Immediate
---
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: nfs-archive
provisioner: nfs.csi.k8s.io
parameters:
  server: archive-nfs.example.com
  path: /archive
reclaimPolicy: Retain
volumeBindingMode: Immediate
EOF
```

### Custom Mount Options

Add mount options to StorageClass:

```hcl
# In kubernetes_storage_class_v1.nfs:
mount_options = [
  "nfsvers=4.1",
  "hard",
  "nolock",
  "rsize=1048576",
  "wsize=1048576",
  "timeo=600"
]
```

### Default StorageClass Behavior

The NFS StorageClass is set as the **default StorageClass** by default (`nfs_storage_class_is_default = true`). This means:

**Benefits:**
- PVCs without `storageClassName` automatically use NFS storage
- Simplified PVC definitions - no need to specify storage class
- Helm charts and operators work out of the box

**Example PVC (no storageClassName needed):**
```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: my-pvc
spec:
  accessModes: [ReadWriteMany]
  resources:
    requests:
      storage: 10Gi
# Will automatically use nfs-csi-storageclass
```

**To disable default behavior:**
```hcl
# In terraform.tfvars
nfs_storage_class_is_default = false
```

**To check default StorageClass:**
```bash
kubectl get storageclass
# Look for (default) annotation
```

## References

- [Octopus Workers Documentation](https://octopus.com/docs/infrastructure/workers)
- [EKS OIDC/IRSA Guide](https://docs.aws.amazon.com/eks/latest/userguide/iam-roles-for-service-accounts.html)
- [Octopus Kubernetes Agent Helm Chart](https://github.com/OctopusDeploy/helm-charts)
- [AWS OIDC in Octopus](https://octopus.com/docs/infrastructure/accounts/aws#aws-account-with-openid-connect)
- [Kubernetes NFS CSI Driver](https://github.com/kubernetes-csi/csi-driver-nfs)
- [NFS CSI Driver Helm Chart](https://github.com/kubernetes-csi/csi-driver-nfs/blob/master/charts/README.md)
- [AWS EFS Documentation](https://docs.aws.amazon.com/efs/)
- [Octopus Terraform Provider v1.5+](https://registry.terraform.io/providers/OctopusDeploy/octopusdeploy/latest)