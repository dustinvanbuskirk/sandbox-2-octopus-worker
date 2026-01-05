# ArgoCD Installation
# Optional installation of ArgoCD for GitOps workflows

# ============================================================================
# ArgoCD Namespace
# ============================================================================

resource "kubernetes_namespace" "argocd" {
  count = var.install_argocd ? 1 : 0

  metadata {
    name = var.argocd_namespace
    labels = {
      name = var.argocd_namespace
    }
  }

  depends_on = [
    module.eks,
    data.aws_eks_cluster.existing,
    null_resource.update_kubeconfig
  ]
}

# ============================================================================
# Local Variables for ArgoCD Configuration
# ============================================================================

locals {
  # Determine service type based on ingress configuration
  argocd_service_type = var.argocd_create_ingress ? "ClusterIP" : var.argocd_server_service_type
  
  # Determine insecure mode based on ingress configuration
  # When using ALB ingress, we MUST use insecure mode (HTTP) because ALB terminates TLS
  argocd_insecure_mode = var.argocd_create_ingress ? true : var.argocd_server_insecure
  
  # Disable built-in ingress when using custom ALB ingress
  argocd_builtin_ingress_enabled = var.argocd_create_ingress ? false : true
}

# ============================================================================
# ArgoCD Helm Release
# ============================================================================

resource "helm_release" "argocd" {
  count      = var.install_argocd ? 1 : 0
  name       = "argocd"
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argo-cd"
  version    = var.argocd_chart_version
  namespace  = var.argocd_namespace

  create_namespace = false
  timeout          = 600
  atomic           = false

  # Basic configuration
  set {
    name  = "global.domain"
    value = var.argocd_create_ingress ? local.argocd_fqdn : var.argocd_domain
  }

  # Server configuration - dynamically set based on ingress
  set {
    name  = "server.service.type"
    value = local.argocd_service_type
  }

  # Disable built-in ingress when using custom ALB ingress
  set {
    name  = "server.ingress.enabled"
    value = local.argocd_builtin_ingress_enabled
  }

  # Set insecure mode based on ingress configuration
  # When using ALB ingress, ArgoCD must run in insecure mode (HTTP)
  # because ALB terminates TLS
  set {
    name  = "server.insecure"
    value = var.argocd_create_ingress ? "true" : var.argocd_server_insecure
  }

  # When using ALB ingress, configure ArgoCD to work behind a proxy
  dynamic "set" {
    for_each = var.argocd_create_ingress ? [1] : []
    content {
      name  = "configs.params.server\\.insecure"
      value = "true"
    }
  }

  # Redis HA configuration
  set {
    name  = "redis-ha.enabled"
    value = var.argocd_redis_ha_enabled
  }

  # Controller replicas
  set {
    name  = "controller.replicas"
    value = var.argocd_controller_replicas
  }

  # Server replicas
  set {
    name  = "server.replicas"
    value = var.argocd_server_replicas
  }

  # Repo server replicas
  set {
    name  = "repoServer.replicas"
    value = var.argocd_repo_server_replicas
  }

  # ApplicationSet controller replicas
  set {
    name  = "applicationSet.replicas"
    value = var.argocd_applicationset_replicas
  }

  # Enable metrics
  set {
    name  = "server.metrics.enabled"
    value = var.argocd_metrics_enabled
  }

  set {
    name  = "controller.metrics.enabled"
    value = var.argocd_metrics_enabled
  }

  set {
    name  = "repoServer.metrics.enabled"
    value = var.argocd_metrics_enabled
  }

  # Resource requests/limits for server
  dynamic "set" {
    for_each = var.argocd_server_resources_requests_cpu != "" ? [1] : []
    content {
      name  = "server.resources.requests.cpu"
      value = var.argocd_server_resources_requests_cpu
    }
  }

  dynamic "set" {
    for_each = var.argocd_server_resources_requests_memory != "" ? [1] : []
    content {
      name  = "server.resources.requests.memory"
      value = var.argocd_server_resources_requests_memory
    }
  }

  dynamic "set" {
    for_each = var.argocd_server_resources_limits_cpu != "" ? [1] : []
    content {
      name  = "server.resources.limits.cpu"
      value = var.argocd_server_resources_limits_cpu
    }
  }

  dynamic "set" {
    for_each = var.argocd_server_resources_limits_memory != "" ? [1] : []
    content {
      name  = "server.resources.limits.memory"
      value = var.argocd_server_resources_limits_memory
    }
  }

  # Pass custom values file if provided
  values = var.argocd_values_file != "" ? [file(var.argocd_values_file)] : []

  depends_on = [
    kubernetes_namespace.argocd,
    module.eks,
    data.aws_eks_cluster.existing,
    # CRITICAL: Depend on ingress so Helm release is destroyed BEFORE ingress during destroy
    # This allows the ingress to be created first during apply, but destroyed last during destroy
    kubernetes_ingress_v1.argocd
  ]
}

# ============================================================================
# Get ArgoCD Initial Admin Password
# ============================================================================

data "kubernetes_secret" "argocd_initial_admin_secret" {
  count = var.install_argocd ? 1 : 0

  metadata {
    name      = "argocd-initial-admin-secret"
    namespace = var.argocd_namespace
  }

  depends_on = [
    helm_release.argocd
  ]
}

# ============================================================================
# ArgoCD IAM Role for Service Account (Optional - for AWS integrations)
# ============================================================================

resource "aws_iam_role" "argocd_sa" {
  count = var.install_argocd && var.create_argocd_irsa_role ? 1 : 0
  name  = var.argocd_irsa_role_name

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
          "${local.oidc_provider}:sub" = "system:serviceaccount:${var.argocd_namespace}:argocd-server"
          "${local.oidc_provider}:aud" = "sts.amazonaws.com"
        }
      }
    }]
  })

  tags = merge(
    local.common_tags,
    {
      Name = var.argocd_irsa_role_name
    }
  )
}

# Policy: Allow ArgoCD to read ECR repositories (if needed)
resource "aws_iam_policy" "argocd_ecr_read" {
  count = var.install_argocd && var.create_argocd_irsa_role && var.argocd_enable_ecr_access ? 1 : 0
  name  = "ArgoCDECRReadAccess"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "ecr:GetAuthorizationToken",
        "ecr:BatchCheckLayerAvailability",
        "ecr:GetDownloadUrlForLayer",
        "ecr:BatchGetImage",
        "ecr:DescribeRepositories",
        "ecr:ListImages"
      ]
      Resource = "*"
    }]
  })

  tags = local.common_tags
}

resource "aws_iam_role_policy_attachment" "argocd_ecr_read" {
  count      = var.install_argocd && var.create_argocd_irsa_role && var.argocd_enable_ecr_access ? 1 : 0
  role       = aws_iam_role.argocd_sa[0].name
  policy_arn = aws_iam_policy.argocd_ecr_read[0].arn
}

# Update ArgoCD server service account with IAM role annotation
resource "null_resource" "annotate_argocd_sa" {
  count = var.install_argocd && var.create_argocd_irsa_role ? 1 : 0

  triggers = {
    role_arn = aws_iam_role.argocd_sa[0].arn
  }

  provisioner "local-exec" {
    command = <<-EOT
      kubectl annotate serviceaccount argocd-server \
        -n ${var.argocd_namespace} \
        eks.amazonaws.com/role-arn=${aws_iam_role.argocd_sa[0].arn} \
        --overwrite
    EOT
  }

  depends_on = [
    helm_release.argocd,
    aws_iam_role.argocd_sa
  ]
}

# ============================================================================
# Local File: ArgoCD Connection Info
# ============================================================================

resource "local_file" "argocd_connection_info" {
  count = var.install_argocd ? 1 : 0

  content = templatefile("${path.module}/argocd-info.tpl", {
    namespace        = var.argocd_namespace
    service_type     = local.argocd_service_type
    domain           = var.argocd_create_ingress ? local.argocd_fqdn : var.argocd_domain
    admin_password   = data.kubernetes_secret.argocd_initial_admin_secret[0].data["password"]
    cluster_name     = local.cluster_name
    aws_region       = var.aws_region
    irsa_role_arn    = var.create_argocd_irsa_role ? aws_iam_role.argocd_sa[0].arn : "Not created"
    ingress_enabled  = var.argocd_create_ingress
    ingress_url      = var.argocd_create_ingress ? "https://${local.argocd_fqdn}" : "N/A"
  })

  filename        = "${path.module}/argocd-connection-${local.cluster_name}.txt"
  file_permission = "0600"

  depends_on = [
    helm_release.argocd,
    data.kubernetes_secret.argocd_initial_admin_secret
  ]
}

# ============================================================================
# ArgoCD Gateway User Configuration
# ============================================================================

# Create ArgoCD ConfigMap with gateway user
resource "null_resource" "create_argocd_gateway_user" {
  count = var.install_argocd && var.create_argocd_gateway_user ? 1 : 0

  triggers = {
    argocd_namespace = var.argocd_namespace
    gateway_username = var.argocd_gateway_username
  }

  provisioner "local-exec" {
    command = <<-EOT
      # Wait for ArgoCD to be ready
      kubectl wait --for=condition=available --timeout=300s deployment/argocd-server -n ${var.argocd_namespace}
      
      # Add gateway user to argocd-cm ConfigMap
      kubectl patch configmap argocd-cm -n ${var.argocd_namespace} --type merge -p '
      {
        "data": {
          "accounts.${var.argocd_gateway_username}": "apiKey, login"
        }
      }'
      
      # Grant admin role to gateway user in argocd-rbac-cm
      kubectl patch configmap argocd-rbac-cm -n ${var.argocd_namespace} --type merge -p '
      {
        "data": {
          "policy.csv": "g, ${var.argocd_gateway_username}, role:admin"
        }
      }'
      
      # Restart ArgoCD server to apply changes
      kubectl rollout restart deployment argocd-server -n ${var.argocd_namespace}
      kubectl rollout status deployment argocd-server -n ${var.argocd_namespace} --timeout=300s
      
      echo "Gateway user ${var.argocd_gateway_username} created successfully"
    EOT
  }

  depends_on = [
    helm_release.argocd
  ]
}

# Generate JWT token for gateway user
resource "null_resource" "generate_argocd_gateway_token" {
  count = var.install_argocd && var.create_argocd_gateway_user ? 1 : 0

  triggers = {
    argocd_namespace = var.argocd_namespace
    argocd_url       = var.argocd_create_ingress ? "https://${local.argocd_fqdn}" : "https://${var.argocd_domain}"
    gateway_username = var.argocd_gateway_username
    admin_password   = data.kubernetes_secret.argocd_initial_admin_secret[0].data["password"]
    cluster_name     = local.cluster_name
    module_path      = path.module
  }

  provisioner "local-exec" {
    command = <<-EOT
      set -e
      
      echo "Waiting for ArgoCD server to be fully ready..."
      kubectl wait --for=condition=available --timeout=300s deployment/argocd-server -n ${self.triggers.argocd_namespace}
      sleep 10
      
      echo "Setting up port-forward to ArgoCD server..."
      kubectl port-forward svc/argocd-server -n ${self.triggers.argocd_namespace} 8080:80 > /dev/null 2>&1 &
      PF_PID=$!
      
      # Wait for port-forward to be ready
      echo "Waiting for port-forward to be ready..."
      sleep 5
      
      # Test connection with simple loop
      i=1
      while [ $i -le 10 ]; do
        if curl -k http://localhost:8080/healthz 2>/dev/null; then
          echo "Port-forward is ready"
          break
        fi
        echo "Waiting for port-forward... attempt $i/10"
        sleep 2
        i=`expr $i + 1`
      done
      
      echo "Logging in to ArgoCD as admin..."
      argocd login localhost:8080 \
        --username admin \
        --password "${self.triggers.admin_password}" \
        --insecure \
        --plaintext
      
      echo "Generating token for user: ${self.triggers.gateway_username}"
      TOKEN=$(argocd account generate-token \
        --account ${self.triggers.gateway_username} \
        --server localhost:8080 \
        --plaintext \
        --insecure)
      
      # Kill port-forward
      kill $PF_PID 2>/dev/null || true
      
      # Verify token was generated
      if [ -z "$TOKEN" ]; then
        echo "ERROR: Token generation failed - token is empty"
        exit 1
      fi
      
      # Get token length using expr
      TOKEN_LEN=$(echo "$TOKEN" | wc -c)
      echo "Token generated successfully (length: $TOKEN_LEN)"
      
      # Save token to file
      echo -n "$TOKEN" > ${self.triggers.module_path}/argocd-gateway-token-${self.triggers.cluster_name}.txt
      chmod 600 ${self.triggers.module_path}/argocd-gateway-token-${self.triggers.cluster_name}.txt
      
      echo "Token saved to file"
    EOT
  }

  depends_on = [
    null_resource.create_argocd_gateway_user,
    helm_release.argocd
  ]
}

# Read the generated token
data "local_file" "argocd_gateway_token" {
  count = var.install_argocd && var.create_argocd_gateway_user ? 1 : 0

  filename = "${path.module}/argocd-gateway-token-${local.cluster_name}.txt"

  depends_on = [
    null_resource.generate_argocd_gateway_token
  ]
}