# Octopus Deploy EKS Auto Mode Worker Setup
# Main resource definitions with Enhanced OIDC Configuration

# ============================================================================
# Data Sources
# ============================================================================

# Get Octopus space
data "octopusdeploy_spaces" "target" {
  partial_name = var.octopus_space_name
  take         = 1
}

locals {
  space_id = data.octopusdeploy_spaces.target.spaces[0].id
}

# Data sources for existing EKS cluster
data "aws_eks_cluster" "existing" {
  count = var.create_eks_cluster ? 0 : 1
  name  = var.eks_cluster_name
}

data "aws_eks_cluster_auth" "existing" {
  count = var.create_eks_cluster ? 0 : 1
  name  = var.eks_cluster_name
}

# ============================================================================
# EKS Auto Mode Cluster
# ============================================================================

# Get current AWS caller identity
data "aws_caller_identity" "current" {}

module "eks" {
  count   = var.create_eks_cluster ? 1 : 0
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.31"

  cluster_name    = var.eks_cluster_name
  cluster_version = var.eks_cluster_version

  cluster_endpoint_public_access           = true
  enable_cluster_creator_admin_permissions = true

  # Enable Auto Mode
  cluster_compute_config = {
    enabled    = true
    node_pools = ["general-purpose"]
  }

  # Enable OIDC provider for IRSA
  enable_irsa = true

  # Do not create access entries - rely on cluster creator permissions
  # Access entries can be problematic with AWS SSO roles
  access_entries = {}

  vpc_id     = var.vpc_id
  subnet_ids = var.subnet_ids

  tags = merge(
    local.common_tags,
    {
      Name     = var.eks_cluster_name
      AutoMode = "enabled"
    }
  )
}

# Update kubeconfig after cluster creation to ensure proper authentication
resource "null_resource" "update_kubeconfig" {
  count = var.create_eks_cluster ? 1 : 0

  triggers = {
    cluster_name = module.eks[0].cluster_name
    region       = var.aws_region
  }

  provisioner "local-exec" {
    command = <<-EOT
      echo "Updating kubeconfig for cluster ${module.eks[0].cluster_name}..."
      aws eks update-kubeconfig --name ${module.eks[0].cluster_name} --region ${var.aws_region}
      echo "Kubeconfig updated successfully"
    EOT
  }

  depends_on = [
    module.eks
  ]
}

# ============================================================================
# OIDC Provider Configuration
# ============================================================================

# Verify OIDC provider for newly created cluster
data "aws_iam_openid_connect_provider" "cluster_verify" {
  count = var.create_eks_cluster ? 1 : 0
  arn   = module.eks[0].oidc_provider_arn

  depends_on = [module.eks]
}

# Get TLS certificate for existing cluster
data "tls_certificate" "existing_cluster" {
  count = var.create_eks_cluster ? 0 : 1
  url   = data.aws_eks_cluster.existing[0].identity[0].oidc[0].issuer
}

# Create OIDC provider for existing cluster if requested
resource "aws_iam_openid_connect_provider" "existing_cluster" {
  count = var.create_eks_cluster ? 0 : (var.create_oidc_provider_for_existing ? 1 : 0)

  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = [data.tls_certificate.existing_cluster[0].certificates[0].sha1_fingerprint]
  url             = data.aws_eks_cluster.existing[0].identity[0].oidc[0].issuer

  tags = merge(
    local.common_tags,
    {
      Name = "${var.eks_cluster_name}-oidc-provider"
      Type = "EKS-OIDC"
    }
  )
}

# ============================================================================
# Kubernetes Provider Configuration Locals
# ============================================================================

locals {
  cluster_endpoint = var.create_eks_cluster ? module.eks[0].cluster_endpoint : data.aws_eks_cluster.existing[0].endpoint
  cluster_ca       = var.create_eks_cluster ? module.eks[0].cluster_certificate_authority_data : data.aws_eks_cluster.existing[0].certificate_authority[0].data
  cluster_name     = var.create_eks_cluster ? module.eks[0].cluster_name : var.eks_cluster_name
  
  # OIDC provider configuration (without https:// prefix)
  oidc_provider = var.create_eks_cluster ? replace(module.eks[0].cluster_oidc_issuer_url, "https://", "") : replace(data.aws_eks_cluster.existing[0].identity[0].oidc[0].issuer, "https://", "")
  
  # OIDC provider ARN
  oidc_provider_arn = var.create_eks_cluster ? module.eks[0].oidc_provider_arn : (
    var.create_oidc_provider_for_existing ? aws_iam_openid_connect_provider.existing_cluster[0].arn : var.existing_oidc_provider_arn
  )
  
  # Full OIDC issuer URL (with https://)
  oidc_issuer_url = var.create_eks_cluster ? module.eks[0].cluster_oidc_issuer_url : data.aws_eks_cluster.existing[0].identity[0].oidc[0].issuer

  # OIDC thumbprint for verification
  oidc_thumbprint = var.create_eks_cluster ? (
    try(data.aws_iam_openid_connect_provider.cluster_verify[0].thumbprint_list[0], "N/A")
  ) : (
    try(data.tls_certificate.existing_cluster[0].certificates[0].sha1_fingerprint, "N/A")
  )
}

data "aws_eks_cluster_auth" "main" {
  count = var.create_eks_cluster ? 1 : 0
  name  = module.eks[0].cluster_name
  
  depends_on = [
    null_resource.update_kubeconfig
  ]
}

# ============================================================================
# OIDC Configuration Validation
# ============================================================================

# Null resource to validate OIDC configuration after cluster creation
resource "null_resource" "validate_oidc" {
  count = var.create_eks_cluster ? 1 : 0

  triggers = {
    cluster_name      = module.eks[0].cluster_name
    oidc_provider_arn = module.eks[0].oidc_provider_arn
    region            = var.aws_region
  }

  provisioner "local-exec" {
    command = <<-EOT
      echo "============================================"
      echo "Validating OIDC Provider Configuration"
      echo "============================================"
      echo ""
      echo "Cluster: ${module.eks[0].cluster_name}"
      echo "OIDC Provider ARN: ${module.eks[0].oidc_provider_arn}"
      echo ""
      
      # Wait for OIDC provider to be available
      echo "Waiting for OIDC provider to become available..."
      sleep 10
      
      # Verify OIDC provider exists
      if aws iam get-open-id-connect-provider \
        --open-id-connect-provider-arn ${module.eks[0].oidc_provider_arn} \
        --region ${var.aws_region} > /dev/null 2>&1; then
        echo "✓ OIDC provider verified successfully"
        
        # Get and display thumbprint
        THUMBPRINT=$(aws iam get-open-id-connect-provider \
          --open-id-connect-provider-arn ${module.eks[0].oidc_provider_arn} \
          --query 'ThumbprintList[0]' --output text)
        echo "✓ OIDC Thumbprint: $THUMBPRINT"
        
        # Verify cluster OIDC issuer
        CLUSTER_ISSUER=$(aws eks describe-cluster \
          --name ${module.eks[0].cluster_name} \
          --region ${var.aws_region} \
          --query 'cluster.identity.oidc.issuer' --output text)
        echo "✓ Cluster OIDC Issuer: $CLUSTER_ISSUER"
        
        echo ""
        echo "============================================"
        echo "OIDC Configuration Valid"
        echo "============================================"
      else
        echo "✗ Failed to verify OIDC provider"
        echo "This may be a timing issue. Run 'terraform apply' again if needed."
        exit 1
      fi
    EOT
  }

  depends_on = [
    module.eks,
    null_resource.update_kubeconfig
  ]
}

# ============================================================================
# Local Variables
# ============================================================================

locals {
  # Determine which worker SA role to use
  worker_sa_role_arn = var.create_worker_sa_role ? aws_iam_role.octopus_worker_sa[0].arn : var.worker_sa_role_arn
  
  # Should we create storage class? - base this only on input variables, not computed values
  # Storage class creation depends on:
  # 1. NFS CSI driver must be installed
  # 2. User wants to create the storage class
  # 3. Either EFS will be created OR an external NFS server is provided
  create_storage_class = var.install_nfs_csi_driver && var.create_nfs_storage_class && (var.create_efs || var.nfs_server != "")
}

# ============================================================================
# IAM Role for Worker Service Account (IRSA) - Optional
# ============================================================================

resource "aws_iam_role" "octopus_worker_sa" {
  count = var.create_worker_sa_role ? 1 : 0
  name  = var.worker_sa_role_name

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Federated = local.oidc_provider_arn
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${local.oidc_provider}:sub" = "system:serviceaccount:octopus-workers:octopus-worker"
          "${local.oidc_provider}:aud" = "sts.amazonaws.com"
        }
      }
    }]
  })

  tags = merge(
    local.common_tags,
    {
      Name = var.worker_sa_role_name
    }
  )
}

# Policy: Allow worker to assume Octopus ECS deployment role - Optional
resource "aws_iam_policy" "worker_assume_octopus_role" {
  count = var.create_worker_sa_role ? 1 : 0
  name  = "OctopusWorkerAssumeECSRole"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "sts:AssumeRole"
      Resource = var.oidc_role_arn
    }]
  })

  tags = local.common_tags
}

resource "aws_iam_role_policy_attachment" "worker_assume_octopus_role" {
  count      = var.create_worker_sa_role ? 1 : 0
  role       = aws_iam_role.octopus_worker_sa[0].name
  policy_arn = aws_iam_policy.worker_assume_octopus_role[0].arn
}

# ============================================================================
# EFS File System for NFS storage
# ============================================================================

resource "aws_efs_file_system" "octopus_workers" {
  count = var.create_efs && var.install_nfs_csi_driver ? 1 : 0

  creation_token   = "${var.eks_cluster_name}-efs"
  performance_mode = var.efs_performance_mode
  throughput_mode  = var.efs_throughput_mode
  encrypted        = true

  # Only set provisioned throughput if mode is provisioned
  provisioned_throughput_in_mibps = var.efs_throughput_mode == "provisioned" ? var.efs_provisioned_throughput_in_mibps : null

  dynamic "lifecycle_policy" {
    for_each = var.enable_efs_lifecycle_policy ? [1] : []
    content {
      transition_to_ia = var.efs_transition_to_ia
    }
  }

  # Transition back to primary storage after first access
  dynamic "lifecycle_policy" {
    for_each = var.enable_efs_lifecycle_policy ? [1] : []
    content {
      transition_to_primary_storage_class = "AFTER_1_ACCESS"
    }
  }

  tags = merge(
    local.common_tags,
    {
      Name    = "${var.eks_cluster_name}-octopus-workers"
      Purpose = "Octopus Workers Shared Storage"
    }
  )
}

# Security group for EFS
resource "aws_security_group" "efs" {
  count = var.create_efs && var.install_nfs_csi_driver ? 1 : 0

  name_prefix = "${var.eks_cluster_name}-efs-"
  description = "Security group for EFS mount targets"
  vpc_id      = var.vpc_id

  ingress {
    description = "NFS from EKS nodes"
    from_port   = 2049
    to_port     = 2049
    protocol    = "tcp"
    # Allow from VPC CIDR
    cidr_blocks = [data.aws_vpc.selected.cidr_block]
  }

  egress {
    description = "Allow all outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(
    local.common_tags,
    {
      Name = "${var.eks_cluster_name}-efs-sg"
    }
  )

  lifecycle {
    create_before_destroy = true
  }
}

# Get VPC details
data "aws_vpc" "selected" {
  id = var.vpc_id
}

# Get subnet details for AZ information
data "aws_subnet" "selected" {
  for_each = toset(var.subnet_ids)
  id       = each.value
}

# Create mount targets in each subnet
resource "aws_efs_mount_target" "octopus_workers" {
  for_each = var.create_efs && var.install_nfs_csi_driver ? toset(var.subnet_ids) : []

  file_system_id  = aws_efs_file_system.octopus_workers[0].id
  subnet_id       = each.value
  security_groups = [aws_security_group.efs[0].id]
}

# EFS Access Point for Octopus workers (optional, for better isolation)
resource "aws_efs_access_point" "octopus_workers" {
  count = var.create_efs && var.install_nfs_csi_driver ? 1 : 0

  file_system_id = aws_efs_file_system.octopus_workers[0].id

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

  tags = merge(
    local.common_tags,
    {
      Name = "${var.eks_cluster_name}-octopus-workers-ap"
    }
  )
}

# ============================================================================
# Kubernetes Resources
# ============================================================================

resource "kubernetes_namespace" "octopus_workers" {
  metadata {
    name = "octopus-workers"
    labels = {
      name = "octopus-workers"
    }
  }
  
  depends_on = [
    null_resource.update_kubeconfig
  ]
}

# Cluster Admin Service Account for debugging
resource "kubernetes_service_account" "cluster_admin" {
  metadata {
    name      = "cluster-admin-sa"
    namespace = "kube-system"
  }
  
  depends_on = [
    null_resource.update_kubeconfig
  ]
}

resource "kubernetes_cluster_role_binding" "cluster_admin" {
  metadata {
    name = "cluster-admin-sa-binding"
  }

  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "ClusterRole"
    name      = "cluster-admin"
  }

  subject {
    kind      = "ServiceAccount"
    name      = kubernetes_service_account.cluster_admin.metadata[0].name
    namespace = kubernetes_service_account.cluster_admin.metadata[0].namespace
  }
}

# Create token secret for cluster admin SA (K8s 1.24+)
resource "kubernetes_secret" "cluster_admin_token" {
  metadata {
    name      = "cluster-admin-token"
    namespace = "kube-system"
    annotations = {
      "kubernetes.io/service-account.name" = kubernetes_service_account.cluster_admin.metadata[0].name
    }
  }

  type = "kubernetes.io/service-account-token"
}

resource "kubernetes_service_account" "octopus_worker" {
  metadata {
    name      = "octopus-worker"
    namespace = kubernetes_namespace.octopus_workers.metadata[0].name
    annotations = {
      "eks.amazonaws.com/role-arn" = local.worker_sa_role_arn
    }
  }
}

# ============================================================================
# Octopus Worker Pool
# ============================================================================

# Create worker pool only if create_worker_pool = true
resource "octopusdeploy_static_worker_pool" "eks" {
  count       = var.create_worker_pool ? 1 : 0
  name        = var.octopus_worker_pool_name
  description = "EKS Auto Mode workers with OIDC and NFS CSI driver support"
  space_id    = local.space_id
  sort_order  = 0
  is_default  = false
  
  lifecycle {
    ignore_changes  = [description, sort_order]
  }
}

# Data source to get worker pool (works for both created and existing pools)
data "octopusdeploy_worker_pools" "selected" {
  ids          = null
  partial_name = var.octopus_worker_pool_name
  skip         = 0
  take         = 1
  space_id     = local.space_id
  
  depends_on = [octopusdeploy_static_worker_pool.eks]
}

locals {
  worker_pool_id = data.octopusdeploy_worker_pools.selected.worker_pools[0].id
}

# ============================================================================
# NFS CSI Driver
# ============================================================================

# Install NFS CSI Driver via Helm
# Note: Version 4.11.0+ uses semver without 'v' prefix
resource "helm_release" "nfs_csi_driver" {
  count      = var.install_nfs_csi_driver ? 1 : 0
  name       = "csi-driver-nfs"
  repository = "https://raw.githubusercontent.com/kubernetes-csi/csi-driver-nfs/master/charts"
  chart      = "csi-driver-nfs"
  version    = "4.12.1"
  namespace  = "kube-system"

  create_namespace = false
  timeout          = 600

  set {
    name  = "controller.replicas"
    value = "2"
  }

  # Do NOT run on control plane for EKS Auto Mode
  # Auto Mode doesn't have control plane nodes accessible for scheduling
  set {
    name  = "controller.runOnControlPlane"
    value = "false"
  }

  depends_on = [
    module.eks,
    data.aws_eks_cluster.existing
  ]
}

# Wait for EFS mount targets to be available
resource "time_sleep" "wait_for_efs" {
  count = var.create_efs && var.install_nfs_csi_driver ? 1 : 0

  depends_on = [aws_efs_mount_target.octopus_workers]

  create_duration = "60s"
}

# Create NFS StorageClass using standard Kubernetes resource
resource "kubernetes_storage_class_v1" "nfs" {
  count = local.create_storage_class ? 1 : 0

  metadata {
    name = var.nfs_storage_class_name
    annotations = {
      "storageclass.kubernetes.io/is-default-class" = var.nfs_storage_class_is_default ? "true" : "false"
    }
  }

  storage_provisioner = "nfs.csi.k8s.io"
  reclaim_policy      = "Retain"
  volume_binding_mode = "Immediate"
  allow_volume_expansion = true

  parameters = {
    # Use the appropriate server based on what was provided/created
    server = var.nfs_server != "" ? var.nfs_server : aws_efs_file_system.octopus_workers[0].dns_name
    share  = var.nfs_share_path
  }

  mount_options = [
    "nfsvers=4.1",
    "hard",
    "nolock"
  ]

  depends_on = [
    helm_release.nfs_csi_driver,
    time_sleep.wait_for_efs,
    aws_efs_file_system.octopus_workers,
    module.eks,
    kubernetes_namespace.octopus_workers
  ]
}

# ============================================================================
# Local Kubeconfig File for Troubleshooting
# ============================================================================

# Create local kubeconfig file using cluster admin token
resource "local_file" "kubeconfig" {
  content = templatefile("${path.module}/kubeconfig.tpl", {
    cluster_name     = local.cluster_name
    cluster_endpoint = local.cluster_endpoint
    cluster_ca       = local.cluster_ca
    token            = kubernetes_secret.cluster_admin_token.data["token"]
  })
  
  filename        = "${path.module}/kubeconfig-${local.cluster_name}"
  file_permission = "0600"

  depends_on = [
    kubernetes_secret.cluster_admin_token
  ]
}

# Also create a kubeconfig using AWS CLI authentication (alternative)
resource "local_file" "kubeconfig_aws" {
  content = templatefile("${path.module}/kubeconfig-aws.tpl", {
    cluster_name     = local.cluster_name
    cluster_endpoint = local.cluster_endpoint
    cluster_ca       = local.cluster_ca
    aws_region       = var.aws_region
  })
  
  filename        = "${path.module}/kubeconfig-${local.cluster_name}-aws"
  file_permission = "0600"

  depends_on = [
    module.eks,
    data.aws_eks_cluster.existing
  ]
}

# ============================================================================
# Deploy Octopus Kubernetes Agent as Worker
# ============================================================================

resource "helm_release" "octopus_worker" {
  name             = "octopus-worker"
  repository       = "oci://registry-1.docker.io"
  chart            = "octopusdeploy/kubernetes-agent"
  version          = "2.*.*"
  namespace        = kubernetes_namespace.octopus_workers.metadata[0].name
  create_namespace = false
  atomic           = false
  timeout          = 600

  set {
    name  = "agent.acceptEula"
    value = "Y"
  }

  # Use cluster name for worker name
  set {
    name  = "agent.name"
    value = local.cluster_name
  }

  set_sensitive {
    name  = "agent.serverApiKey"
    value = var.octopus_api_key
  }

  set {
    name  = "agent.serverUrl"
    value = var.octopus_server_url
  }

  set {
    name  = "agent.serverCommsAddress"
    value = var.octopus_polling_url
  }

  set {
    name  = "scriptPods.serviceAccount.annotations.eks\\.amazonaws\\.com/role-arn"
    value = var.oidc_role_arn
  }

  set {
    name  = "agent.space"
    value = var.octopus_space_name
  }

  # Configure as Worker (not deployment target)
  set {
    name  = "agent.worker.enabled"
    value = "true"
  }

  set_list {
    name  = "agent.worker.initial.workerPools"
    value = [local.worker_pool_id]
  }

  # Disable deployment target mode
  set {
    name  = "agent.deploymentTarget.enabled"
    value = "false"
  }

  # Replica count
  set {
    name  = "replicaCount"
    value = var.octopus_worker_count
  }

  # Use existing service account with IAM role
  set {
    name  = "serviceAccount.create"
    value = "false"
  }

  set {
    name  = "serviceAccount.name"
    value = kubernetes_service_account.octopus_worker.metadata[0].name
  }

  # Resource requests for Auto Mode
  set {
    name  = "resources.requests.cpu"
    value = "500m"
  }

  set {
    name  = "resources.requests.memory"
    value = "1Gi"
  }

  set {
    name  = "resources.limits.cpu"
    value = "1000m"
  }

  set {
    name  = "resources.limits.memory"
    value = "2Gi"
  }

  depends_on = [
    data.octopusdeploy_worker_pools.selected,
    kubernetes_service_account.octopus_worker,
    helm_release.nfs_csi_driver
  ]
}

# ============================================================================
# Cleanup Octopus Worker on Destroy
# ============================================================================

# This resource ensures the worker is deregistered from Octopus before destroying
resource "null_resource" "cleanup_octopus_worker" {
  triggers = {
    worker_name      = local.cluster_name
    space_id         = local.space_id
    octopus_url      = var.octopus_server_url
    octopus_api_key  = var.octopus_api_key
  }

  provisioner "local-exec" {
    when    = destroy
    command = <<-EOT
      echo "Attempting to deregister worker '${self.triggers.worker_name}' from Octopus Deploy..."
      
      # Get worker ID by name
      WORKER_ID=$(curl -s -H "X-Octopus-ApiKey: ${self.triggers.octopus_api_key}" \
        "${self.triggers.octopus_url}/api/${self.triggers.space_id}/workers/all" | \
        jq -r '.[] | select(.Name=="${self.triggers.worker_name}") | .Id' | head -n 1)
      
      if [ -n "$WORKER_ID" ] && [ "$WORKER_ID" != "null" ]; then
        echo "Found worker ID: $WORKER_ID"
        echo "Deleting worker from Octopus Deploy..."
        
        curl -X DELETE -H "X-Octopus-ApiKey: ${self.triggers.octopus_api_key}" \
          "${self.triggers.octopus_url}/api/${self.triggers.space_id}/workers/$WORKER_ID"
        
        echo "Worker deregistered successfully"
      else
        echo "Worker '${self.triggers.worker_name}' not found in Octopus Deploy (may have been already deleted)"
      fi
    EOT
    on_failure = continue
  }

  depends_on = [
    helm_release.octopus_worker
  ]
}