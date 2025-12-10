# NFS CSI Driver Quick Reference

## Configuration Options

### Basic Setup (AWS EFS)

```hcl
install_nfs_csi_driver   = true
nfs_server               = "fs-12345678.efs.us-east-1.amazonaws.com"
nfs_share_path           = "/"
create_nfs_storage_class = true
nfs_storage_class_name   = "nfs-csi-storageclass"
```

### Traditional NFS Server

```hcl
install_nfs_csi_driver   = true
nfs_server               = "192.168.1.100"  # Or nfs.example.com
nfs_share_path           = "/exports/octopus"
create_nfs_storage_class = true
```

### Skip NFS Installation

```hcl
install_nfs_csi_driver = false
```

### Install Driver, Manual StorageClass

```hcl
install_nfs_csi_driver   = true
create_nfs_storage_class = false  # Create manually
```

## Quick Verification Commands

```bash
# Check CSI driver installation
kubectl get pods -n kube-system -l app=csi-nfs-controller
kubectl get csidrivers | grep nfs

# Check StorageClass
kubectl get storageclass
kubectl describe storageclass nfs-csi-storageclass

# Test with PVC
kubectl apply -f - <<EOF
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: test-nfs
  namespace: default
spec:
  accessModes: [ReadWriteMany]
  storageClassName: nfs-csi-storageclass
  resources:
    requests:
      storage: 1Gi
EOF

# Check PVC bound
kubectl get pvc test-nfs -w

# Cleanup
kubectl delete pvc test-nfs
```

## Common Use Cases

### 1. Shared Worker Cache

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: worker-package-cache
  namespace: octopus-workers
spec:
  accessModes:
    - ReadWriteMany
  storageClassName: nfs-csi-storageclass
  resources:
    requests:
      storage: 50Gi
```

Mount in workers:
```yaml
volumeMounts:
- name: cache
  mountPath: /root/.nuget/packages
volumes:
- name: cache
  persistentVolumeClaim:
    claimName: worker-package-cache
```

### 2. Shared Build Artifacts

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: build-artifacts
  namespace: octopus-workers
spec:
  accessModes:
    - ReadWriteMany
  storageClassName: nfs-csi-storageclass
  resources:
    requests:
      storage: 100Gi
```

### 3. Centralized Logs

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: worker-logs
  namespace: octopus-workers
spec:
  accessModes:
    - ReadWriteMany
  storageClassName: nfs-csi-storageclass
  resources:
    requests:
      storage: 20Gi
```

## AWS EFS Setup

### Create EFS File System

```bash
# Create EFS file system
aws efs create-file-system \
  --performance-mode generalPurpose \
  --throughput-mode bursting \
  --encrypted \
  --tags Key=Name,Value=octopus-workers-efs \
  --region us-east-1

# Get file system ID
FILE_SYSTEM_ID=$(aws efs describe-file-systems \
  --query 'FileSystems[?Name==`octopus-workers-efs`].FileSystemId' \
  --output text)

# Create mount targets in each subnet
aws efs create-mount-target \
  --file-system-id $FILE_SYSTEM_ID \
  --subnet-id subnet-xxx \
  --security-groups sg-xxx \
  --region us-east-1

# Get DNS name for use in Terraform
echo "fs-${FILE_SYSTEM_ID}.efs.us-east-1.amazonaws.com"
```

### Security Group Rules

Ensure EKS node security group allows NFS:

```bash
# Allow NFS traffic from EKS nodes
aws ec2 authorize-security-group-ingress \
  --group-id sg-efs-xxx \
  --protocol tcp \
  --port 2049 \
  --source-group sg-eks-nodes-xxx
```

## Troubleshooting

### PVC Stuck in Pending

**Check:**
```bash
# PVC events
kubectl describe pvc <pvc-name>

# CSI driver logs
kubectl logs -n kube-system -l app=csi-nfs-controller -c nfs

# Test connectivity
kubectl run -it nfs-test --image=busybox --rm --restart=Never -- sh
# Inside pod: ping <nfs-server>
```

**Common Causes:**
- Security group blocking port 2049
- Incorrect NFS server address
- NFS server unreachable
- Invalid share path

### Driver Not Installing

**Check:**
```bash
# Helm status
helm status csi-driver-nfs -n kube-system

# Driver pods
kubectl get pods -n kube-system -l app.kubernetes.io/name=csi-driver-nfs

# Events
kubectl get events -n kube-system --sort-by='.lastTimestamp' | grep nfs
```

**Common Causes:**
- Insufficient cluster permissions
- Conflicting CSI drivers
- Resource constraints

### Mount Failures

**Check:**
```bash
# Pod events
kubectl describe pod <pod-name>

# Node logs (if accessible)
kubectl logs -n kube-system <csi-nfs-node-pod>

# Test manual mount
kubectl run -it nfs-test --image=busybox --rm --restart=Never -- sh
# mount -t nfs4 <server>:<path> /mnt
```

**Common Causes:**
- Wrong NFS version (try nfsvers=3 or nfsvers=4.1)
- Server not exporting path
- Mount options incompatible

## Performance Tuning

### Storage Class with Optimized Mount Options

```yaml
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: nfs-csi-fast
provisioner: nfs.csi.k8s.io
parameters:
  server: fs-xxx.efs.us-east-1.amazonaws.com
  path: /
mountOptions:
  - nfsvers=4.1
  - rsize=1048576    # 1MB read buffer
  - wsize=1048576    # 1MB write buffer
  - hard             # Hard mount for reliability
  - timeo=600        # 60 second timeout
  - retrans=2        # Retry twice
  - noresvport       # Use non-privileged ports
```

### EFS Performance Modes

**General Purpose** (default):
- Up to 7,000 IOPS
- Lowest latency
- Best for most workloads

**Max I/O**:
- Up to 500,000 IOPS
- Higher latency
- Best for many parallel operations

**Throughput Modes**:
- **Bursting**: Scales with storage size
- **Provisioned**: Fixed throughput regardless of size
- **Elastic**: Automatic scaling (recommended)

## Cost Optimization

### EFS Lifecycle Management

```bash
# Enable lifecycle management (move to IA after 30 days)
aws efs put-lifecycle-configuration \
  --file-system-id $FILE_SYSTEM_ID \
  --lifecycle-policies \
    TransitionToIA=AFTER_30_DAYS,TransitionToPrimaryStorageClass=AFTER_1_ACCESS
```

**Costs:**
- Standard: $0.30/GB-month
- Infrequent Access (IA): $0.025/GB-month (saves 92%)

### Monitor Usage

```bash
# Get EFS metrics
aws cloudwatch get-metric-statistics \
  --namespace AWS/EFS \
  --metric-name BurstCreditBalance \
  --dimensions Name=FileSystemId,Value=$FILE_SYSTEM_ID \
  --start-time $(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%S) \
  --end-time $(date -u +%Y-%m-%dT%H:%M:%S) \
  --period 300 \
  --statistics Average
```

## Access Modes

### ReadWriteMany (RWX)
Multiple pods can read and write simultaneously.
```yaml
accessModes: [ReadWriteMany]
```
**Use for:** Shared caches, logs, artifacts

### ReadWriteOnce (RWO)
Single pod can read and write.
```yaml
accessModes: [ReadWriteOnce]
```
**Use for:** Database storage (though NFS not ideal for DB)

### ReadOnlyMany (ROX)
Multiple pods can read only.
```yaml
accessModes: [ReadOnlyMany]
```
**Use for:** Shared configuration, static content

## Advanced Patterns

### Dynamic Subdirectories per PVC

```yaml
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: nfs-csi-dynamic
provisioner: nfs.csi.k8s.io
parameters:
  server: fs-xxx.efs.us-east-1.amazonaws.com
  path: /
  # Creates subdirectory: /<namespace>-<pvc-name>
  subDir: "${pvc.metadata.namespace}-${pvc.metadata.name}"
```

### Multiple Storage Classes

```yaml
# Fast storage for active workloads
---
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: nfs-fast
provisioner: nfs.csi.k8s.io
parameters:
  server: fast-efs.amazonaws.com
  path: /

# Slower, cheaper storage for archives
---
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: nfs-archive
provisioner: nfs.csi.k8s.io
parameters:
  server: archive-efs.amazonaws.com
  path: /
```

## Integration with Octopus Workers

### Add Shared Cache to Workers

Modify Helm values in `octopus-worker.tf`:

```hcl
# Add to helm_release.octopus_worker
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
  value = "50Gi"
}

set {
  name  = "persistence.mountPath"
  value = "/var/cache/octopus"
}
```

### Manual PVC for Workers

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: octopus-worker-shared
  namespace: octopus-workers
spec:
  accessModes: [ReadWriteMany]
  storageClassName: nfs-csi-storageclass
  resources:
    requests:
      storage: 100Gi
```

Then reference in pod spec.

## Useful Commands

```bash
# List all PVCs using NFS
kubectl get pvc -A --field-selector spec.storageClassName=nfs-csi-storageclass

# Check NFS driver version
kubectl get deployment -n kube-system csi-nfs-controller -o jsonpath='{.spec.template.spec.containers[0].image}'

# Restart NFS driver
kubectl rollout restart deployment csi-nfs-controller -n kube-system
kubectl rollout restart daemonset csi-nfs-node -n kube-system

# View driver configuration
helm get values csi-driver-nfs -n kube-system

# Check mount points on a node
kubectl debug node/<node-name> -it --image=busybox -- sh
# Inside: mount | grep nfs
```

## Resources

- [NFS CSI Driver GitHub](https://github.com/kubernetes-csi/csi-driver-nfs)
- [AWS EFS Documentation](https://docs.aws.amazon.com/efs/)
- [Kubernetes CSI Documentation](https://kubernetes-csi.github.io/docs/)
- [NFS Best Practices](https://kubernetes.io/docs/concepts/storage/volumes/#nfs)