# External DNS Installation
# Automatically manages DNS records in Route53 for Kubernetes resources
# This file handles External DNS installation with IRSA for Route53 access

# ============================================================================
# External DNS Namespace
# ============================================================================

resource "kubernetes_namespace" "external_dns" {
  count = var.install_external_dns ? 1 : 0

  metadata {
    name = var.external_dns_namespace
    labels = {
      name = var.external_dns_namespace
    }
  }

  depends_on = [
    module.eks,
    data.aws_eks_cluster.existing,
    null_resource.update_kubeconfig
  ]
}

# ============================================================================
# IAM Role for External DNS (IRSA)
# ============================================================================

resource "aws_iam_role" "external_dns" {
  count = var.install_external_dns && var.create_external_dns_irsa_role ? 1 : 0
  name  = var.external_dns_irsa_role_name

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
          "${local.oidc_provider}:sub" = "system:serviceaccount:${var.external_dns_namespace}:external-dns"
          "${local.oidc_provider}:aud" = "sts.amazonaws.com"
        }
      }
    }]
  })

  tags = merge(
    local.common_tags,
    {
      Name = var.external_dns_irsa_role_name
    }
  )
}

# ============================================================================
# IAM Policy for External DNS - Route53 Access
# ============================================================================

resource "aws_iam_policy" "external_dns_route53" {
  count = var.install_external_dns && var.create_external_dns_irsa_role ? 1 : 0
  name  = "ExternalDNSRoute53Access"

  description = "Allow External DNS to manage Route53 records"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "route53:ChangeResourceRecordSets"
        ]
        # Fix: Ensure Resource is always a valid list
        Resource = length(var.external_dns_zone_id_filters) > 0 ? [
          for zone_id in var.external_dns_zone_id_filters :
          "arn:aws:route53:::hostedzone/${zone_id}"
        ] : ["arn:aws:route53:::hostedzone/*"]
      },
      {
        Effect = "Allow"
        Action = [
          "route53:ListHostedZones",
          "route53:ListResourceRecordSets",
          "route53:ListTagsForResource"
        ]
        Resource = ["*"]
      }
    ]
  })

  tags = local.common_tags
}

resource "aws_iam_role_policy_attachment" "external_dns_route53" {
  count      = var.install_external_dns && var.create_external_dns_irsa_role ? 1 : 0
  role       = aws_iam_role.external_dns[0].name
  policy_arn = aws_iam_policy.external_dns_route53[0].arn
}

# ============================================================================
# External DNS Helm Release
# ============================================================================

resource "helm_release" "external_dns" {
  count      = var.install_external_dns ? 1 : 0
  name       = "external-dns"
  repository = "https://kubernetes-sigs.github.io/external-dns"
  chart      = "external-dns"
  version    = var.external_dns_chart_version
  namespace  = var.external_dns_namespace

  create_namespace = false
  timeout          = 600
  atomic           = false

  # AWS Provider Configuration
  set {
    name  = "provider"
    value = "aws"
  }

  set {
    name  = "aws.region"
    value = var.aws_region
  }

  # Policy: sync or upsert-only
  set {
    name  = "policy"
    value = var.external_dns_policy
  }

  # Domain Filters - restrict to specific domains
  dynamic "set" {
    for_each = var.external_dns_domain_filters
    content {
      name  = "domainFilters[${set.key}]"
      value = set.value
    }
  }

  # Zone ID Filters - restrict to specific hosted zones
  dynamic "set" {
    for_each = var.external_dns_zone_id_filters
    content {
      name  = "zoneIdFilters[${set.key}]"
      value = set.value
    }
  }

  # TXT Owner ID - unique identifier for this External DNS instance
  set {
    name  = "txtOwnerId"
    value = var.external_dns_txt_owner_id != "" ? var.external_dns_txt_owner_id : local.cluster_name
  }

  # TXT Prefix - prefix for TXT records
  set {
    name  = "txtPrefix"
    value = var.external_dns_txt_prefix
  }

  # Source Configuration - which Kubernetes resources to watch
  set {
    name  = "sources"
    value = "{${join(",", var.external_dns_sources)}}"
  }

  # Service Account Configuration with IRSA
  set {
    name  = "serviceAccount.create"
    value = "true"
  }

  set {
    name  = "serviceAccount.name"
    value = "external-dns"
  }

  set {
    name  = "serviceAccount.annotations.eks\\.amazonaws\\.com/role-arn"
    value = var.create_external_dns_irsa_role ? aws_iam_role.external_dns[0].arn : var.external_dns_existing_role_arn
  }

  # Log Level
  set {
    name  = "logLevel"
    value = var.external_dns_log_level
  }

  # Log Format
  set {
    name  = "logFormat"
    value = var.external_dns_log_format
  }

  # Interval for DNS updates
  set {
    name  = "interval"
    value = var.external_dns_interval
  }

  # Trigger loop on create (useful for immediate synchronization)
  set {
    name  = "triggerLoopOnEvent"
    value = var.external_dns_trigger_loop_on_event
  }

  # Registry Type - use TXT records to track ownership
  set {
    name  = "registry"
    value = "txt"
  }

  # Resource requests/limits
  dynamic "set" {
    for_each = var.external_dns_resources_requests_cpu != "" ? [1] : []
    content {
      name  = "resources.requests.cpu"
      value = var.external_dns_resources_requests_cpu
    }
  }

  dynamic "set" {
    for_each = var.external_dns_resources_requests_memory != "" ? [1] : []
    content {
      name  = "resources.requests.memory"
      value = var.external_dns_resources_requests_memory
    }
  }

  dynamic "set" {
    for_each = var.external_dns_resources_limits_cpu != "" ? [1] : []
    content {
      name  = "resources.limits.cpu"
      value = var.external_dns_resources_limits_cpu
    }
  }

  dynamic "set" {
    for_each = var.external_dns_resources_limits_memory != "" ? [1] : []
    content {
      name  = "resources.limits.memory"
      value = var.external_dns_resources_limits_memory
    }
  }

  # Replica count
  set {
    name  = "replicaCount"
    value = var.external_dns_replica_count
  }

  # Additional settings for production
  dynamic "set" {
    for_each = var.external_dns_dry_run ? [1] : []
    content {
      name  = "dryRun"
      value = "true"
    }
  }

  # Pass custom values file if provided
  values = var.external_dns_values_file != "" ? [file(var.external_dns_values_file)] : []

  depends_on = [
    kubernetes_namespace.external_dns,
    aws_iam_role.external_dns,
    aws_iam_role_policy_attachment.external_dns_route53,
    # Ensure ALB controller is installed first if both are enabled
    helm_release.aws_load_balancer_controller,
    module.eks,
    data.aws_eks_cluster.existing
  ]
}

# ============================================================================
# Local File: External DNS Connection Info
# ============================================================================

resource "local_file" "external_dns_connection_info" {
  count = var.install_external_dns ? 1 : 0

  content = templatefile("${path.module}/external-dns-info.tpl", {
    namespace       = var.external_dns_namespace
    cluster_name    = local.cluster_name
    aws_region      = var.aws_region
    irsa_role_arn   = var.create_external_dns_irsa_role ? aws_iam_role.external_dns[0].arn : var.external_dns_existing_role_arn
    domain_filters  = var.external_dns_domain_filters
    zone_id_filters = var.external_dns_zone_id_filters
    policy          = var.external_dns_policy
    sources         = var.external_dns_sources
    txt_owner_id    = var.external_dns_txt_owner_id != "" ? var.external_dns_txt_owner_id : local.cluster_name
    dry_run         = var.external_dns_dry_run
  })

  filename        = "${path.module}/external-dns-connection-${local.cluster_name}.txt"
  file_permission = "0600"

  depends_on = [
    helm_release.external_dns
  ]
}