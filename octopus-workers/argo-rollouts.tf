# Argo Rollouts Installation
# Optional installation of Argo Rollouts for progressive delivery

# ============================================================================
# Argo Rollouts Namespace
# ============================================================================

resource "kubernetes_namespace" "argo_rollouts" {
  count = var.install_argo_rollouts ? 1 : 0

  metadata {
    name = var.argo_rollouts_namespace
    labels = {
      name = var.argo_rollouts_namespace
    }
  }

  depends_on = [
    module.eks,
    data.aws_eks_cluster.existing,
    null_resource.update_kubeconfig
  ]
}

# ============================================================================
# Argo Rollouts Helm Release
# ============================================================================

resource "helm_release" "argo_rollouts" {
  count      = var.install_argo_rollouts ? 1 : 0
  name       = "argo-rollouts"
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argo-rollouts"
  version    = var.argo_rollouts_chart_version
  namespace  = var.argo_rollouts_namespace

  create_namespace = false
  timeout          = 600
  atomic           = false

  # Controller replicas
  set {
    name  = "controller.replicas"
    value = var.argo_rollouts_controller_replicas
  }

  # Enable metrics
  set {
    name  = "controller.metrics.enabled"
    value = var.argo_rollouts_metrics_enabled
  }

  # ServiceMonitor for Prometheus (if using Prometheus Operator)
  set {
    name  = "controller.metrics.serviceMonitor.enabled"
    value = var.argo_rollouts_service_monitor_enabled
  }

  # Resource requests/limits for controller
  dynamic "set" {
    for_each = var.argo_rollouts_controller_resources_requests_cpu != "" ? [1] : []
    content {
      name  = "controller.resources.requests.cpu"
      value = var.argo_rollouts_controller_resources_requests_cpu
    }
  }

  dynamic "set" {
    for_each = var.argo_rollouts_controller_resources_requests_memory != "" ? [1] : []
    content {
      name  = "controller.resources.requests.memory"
      value = var.argo_rollouts_controller_resources_requests_memory
    }
  }

  dynamic "set" {
    for_each = var.argo_rollouts_controller_resources_limits_cpu != "" ? [1] : []
    content {
      name  = "controller.resources.limits.cpu"
      value = var.argo_rollouts_controller_resources_limits_cpu
    }
  }

  dynamic "set" {
    for_each = var.argo_rollouts_controller_resources_limits_memory != "" ? [1] : []
    content {
      name  = "controller.resources.limits.memory"
      value = var.argo_rollouts_controller_resources_limits_memory
    }
  }

  # Dashboard (optional UI)
  set {
    name  = "dashboard.enabled"
    value = var.argo_rollouts_dashboard_enabled
  }

  dynamic "set" {
    for_each = var.argo_rollouts_dashboard_enabled ? [1] : []
    content {
      name  = "dashboard.service.type"
      value = var.argo_rollouts_dashboard_service_type
    }
  }

  # Pass custom values file if provided
  values = var.argo_rollouts_values_file != "" ? [file(var.argo_rollouts_values_file)] : []

  depends_on = [
    kubernetes_namespace.argo_rollouts,
    module.eks,
    data.aws_eks_cluster.existing
  ]
}

# ============================================================================
# Argo Rollouts IAM Role for Service Account (Optional - for AWS integrations)
# ============================================================================

resource "aws_iam_role" "argo_rollouts_sa" {
  count = var.install_argo_rollouts && var.create_argo_rollouts_irsa_role ? 1 : 0
  name  = var.argo_rollouts_irsa_role_name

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
          "${local.oidc_provider}:sub" = "system:serviceaccount:${var.argo_rollouts_namespace}:argo-rollouts"
          "${local.oidc_provider}:aud" = "sts.amazonaws.com"
        }
      }
    }]
  })

  tags = merge(
    local.common_tags,
    {
      Name = var.argo_rollouts_irsa_role_name
    }
  )
}

# Policy: Allow Argo Rollouts to interact with AWS services (CloudWatch, etc.)
resource "aws_iam_policy" "argo_rollouts_cloudwatch" {
  count = var.install_argo_rollouts && var.create_argo_rollouts_irsa_role && var.argo_rollouts_enable_cloudwatch_access ? 1 : 0
  name  = "ArgoRolloutsCloudWatchAccess"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "cloudwatch:GetMetricData",
        "cloudwatch:GetMetricStatistics",
        "cloudwatch:ListMetrics"
      ]
      Resource = "*"
    }]
  })

  tags = local.common_tags
}

resource "aws_iam_role_policy_attachment" "argo_rollouts_cloudwatch" {
  count      = var.install_argo_rollouts && var.create_argo_rollouts_irsa_role && var.argo_rollouts_enable_cloudwatch_access ? 1 : 0
  role       = aws_iam_role.argo_rollouts_sa[0].name
  policy_arn = aws_iam_policy.argo_rollouts_cloudwatch[0].arn
}

# Update Argo Rollouts service account with IAM role annotation
resource "null_resource" "annotate_argo_rollouts_sa" {
  count = var.install_argo_rollouts && var.create_argo_rollouts_irsa_role ? 1 : 0

  triggers = {
    role_arn = aws_iam_role.argo_rollouts_sa[0].arn
  }

  provisioner "local-exec" {
    command = <<-EOT
      kubectl annotate serviceaccount argo-rollouts \
        -n ${var.argo_rollouts_namespace} \
        eks.amazonaws.com/role-arn=${aws_iam_role.argo_rollouts_sa[0].arn} \
        --overwrite
    EOT
  }

  depends_on = [
    helm_release.argo_rollouts,
    aws_iam_role.argo_rollouts_sa
  ]
}

# ============================================================================
# Local File: Argo Rollouts Connection Info
# ============================================================================

resource "local_file" "argo_rollouts_connection_info" {
  count = var.install_argo_rollouts ? 1 : 0

  content = templatefile("${path.module}/argo-rollouts-info.tpl", {
    namespace          = var.argo_rollouts_namespace
    cluster_name       = local.cluster_name
    aws_region         = var.aws_region
    irsa_role_arn      = var.create_argo_rollouts_irsa_role ? aws_iam_role.argo_rollouts_sa[0].arn : "Not created"
    dashboard_enabled  = var.argo_rollouts_dashboard_enabled
    dashboard_service_type = var.argo_rollouts_dashboard_service_type
  })

  filename        = "${path.module}/argo-rollouts-connection-${local.cluster_name}.txt"
  file_permission = "0600"

  depends_on = [
    helm_release.argo_rollouts
  ]
}