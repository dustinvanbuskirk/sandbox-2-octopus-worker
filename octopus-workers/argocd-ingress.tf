# ArgoCD Ingress with Shared ALB and External DNS
# Uses centralized domain and certificate configuration from domain-certificate.tf

# ============================================================================
# Local Variables
# ============================================================================

locals {
  # ArgoCD FQDN - uses cluster domain configuration
  argocd_fqdn = var.install_argocd && var.argocd_create_ingress ? (
    var.argocd_ingress_subdomain != "" ? 
    "${var.argocd_ingress_subdomain}.${local.cluster_fqdn}" : 
    "argocd.${local.cluster_fqdn}"
  ) : ""

  # ArgoCD URL for gateway
  argocd_url_for_gateway = var.install_argocd ? (
    var.argocd_create_ingress ? "https://${local.argocd_fqdn}" : "https://${var.argocd_domain}"
  ) : ""

  # Additional Helm values for ArgoCD when using ALB Ingress
  argocd_ingress_helm_values = var.install_argocd && var.argocd_create_ingress ? [
    <<-EOT
    server:
      service:
        type: ClusterIP
      ingress:
        enabled: false
    configs:
      params:
        server.insecure: false
    EOT
  ] : []
}

# ============================================================================
# AWS Load Balancer Controller (Required for ALB Ingress)
# ============================================================================

# Install AWS Load Balancer Controller via Helm
resource "helm_release" "aws_load_balancer_controller" {
  count = var.install_argocd && var.argocd_create_ingress && var.argocd_install_alb_controller ? 1 : 0

  name       = "aws-load-balancer-controller"
  repository = "https://aws.github.io/eks-charts"
  chart      = "aws-load-balancer-controller"
  version    = var.argocd_alb_controller_version
  namespace  = "kube-system"

  set {
    name  = "clusterName"
    value = local.cluster_name
  }

  # Explicitly set VPC ID to avoid EC2 metadata issues
  set {
    name  = "vpcId"
    value = var.vpc_id
  }

  # Set AWS region
  set {
    name  = "region"
    value = var.aws_region
  }

  set {
    name  = "serviceAccount.create"
    value = "true"
  }

  set {
    name  = "serviceAccount.name"
    value = "aws-load-balancer-controller"
  }

  set {
    name  = "serviceAccount.annotations.eks\\.amazonaws\\.com/role-arn"
    value = var.argocd_create_alb_controller_role ? aws_iam_role.aws_load_balancer_controller[0].arn : var.argocd_existing_alb_controller_role_arn
  }

  # Disable service mutator webhook to avoid metadata access issues
  set {
    name  = "enableServiceMutatorWebhook"
    value = "false"
  }

  depends_on = [
    module.eks,
    data.aws_eks_cluster.existing,
    aws_iam_role.aws_load_balancer_controller,
    aws_iam_role_policy_attachment.aws_load_balancer_controller
  ]
}

# Wait for IAM permissions to propagate before creating ingress
resource "time_sleep" "wait_for_iam_propagation" {
  count = var.install_argocd && var.argocd_create_ingress && var.argocd_install_alb_controller ? 1 : 0

  depends_on = [
    helm_release.aws_load_balancer_controller,
    aws_iam_role_policy_attachment.aws_load_balancer_controller
  ]

  create_duration = "30s"
}

# IAM Role for AWS Load Balancer Controller
resource "aws_iam_role" "aws_load_balancer_controller" {
  count = var.install_argocd && var.argocd_create_ingress && var.argocd_install_alb_controller && var.argocd_create_alb_controller_role ? 1 : 0

  name = "${local.cluster_name}-aws-load-balancer-controller"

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
          "${local.oidc_provider}:sub" = "system:serviceaccount:kube-system:aws-load-balancer-controller"
          "${local.oidc_provider}:aud" = "sts.amazonaws.com"
        }
      }
    }]
  })

  tags = merge(
    local.common_tags,
    {
      Name = "${local.cluster_name}-aws-load-balancer-controller"
    }
  )
}

# Check if the policy already exists
data "aws_iam_policy" "aws_load_balancer_controller_existing" {
  count = var.install_argocd && var.argocd_create_ingress && var.argocd_install_alb_controller && var.argocd_create_alb_controller_role ? 1 : 0

  arn = "arn:aws:iam::${var.aws_account_id}:policy/AWSLoadBalancerControllerIAMPolicy"
}

# Create the policy only if it doesn't exist
resource "aws_iam_policy" "aws_load_balancer_controller" {
  count = var.install_argocd && var.argocd_create_ingress && var.argocd_install_alb_controller && var.argocd_create_alb_controller_role && var.argocd_create_alb_controller_policy && length(data.aws_iam_policy.aws_load_balancer_controller_existing) == 0 ? 1 : 0

  name        = "AWSLoadBalancerControllerIAMPolicy"
  path        = "/"
  description = "IAM policy for AWS Load Balancer Controller"

  policy = file("${path.module}/alb-controller-iam-policy.json")

  tags = local.common_tags
}

# Determine which policy ARN to use (existing or newly created)
locals {
  alb_controller_policy_arn = var.install_argocd && var.argocd_create_ingress && var.argocd_install_alb_controller && var.argocd_create_alb_controller_role ? (
    length(data.aws_iam_policy.aws_load_balancer_controller_existing) > 0 ? 
    data.aws_iam_policy.aws_load_balancer_controller_existing[0].arn : 
    aws_iam_policy.aws_load_balancer_controller[0].arn
  ) : ""
}

# Attach policy to Load Balancer Controller role
resource "aws_iam_role_policy_attachment" "aws_load_balancer_controller" {
  count = var.install_argocd && var.argocd_create_ingress && var.argocd_install_alb_controller && var.argocd_create_alb_controller_role ? 1 : 0

  policy_arn = local.alb_controller_policy_arn
  role       = aws_iam_role.aws_load_balancer_controller[0].name
}

# ============================================================================
# ArgoCD Ingress Resource - Using Shared ALB and External DNS
# ============================================================================

resource "kubernetes_ingress_v1" "argocd" {
  count = var.install_argocd && var.argocd_create_ingress ? 1 : 0

  metadata {
    name      = "argocd-server"
    namespace = var.argocd_namespace

    annotations = merge(
      {
        # ============================================
        # Shared ALB Configuration
        # ============================================
        "alb.ingress.kubernetes.io/group.name"  = local.shared_alb_group_name
        "alb.ingress.kubernetes.io/group.order" = local.argocd_alb_group_order
        
        # ALB Settings
        "alb.ingress.kubernetes.io/scheme"           = var.shared_alb_scheme
        "alb.ingress.kubernetes.io/target-type"      = "ip"
        "alb.ingress.kubernetes.io/backend-protocol" = "HTTP"
        
        # Certificate and SSL
        "alb.ingress.kubernetes.io/certificate-arn" = local.shared_alb_cert_arn
        "alb.ingress.kubernetes.io/listen-ports"    = "[{\"HTTPS\":443}, {\"HTTP\":80}]"
        "alb.ingress.kubernetes.io/ssl-redirect"    = "443"
        
        # Health Check
        "alb.ingress.kubernetes.io/healthcheck-path"     = "/healthz"
        "alb.ingress.kubernetes.io/healthcheck-protocol" = "HTTP"
        "alb.ingress.kubernetes.io/healthcheck-port"     = "traffic-port"
        "alb.ingress.kubernetes.io/success-codes"        = "200"
        
        # Subnets
        "alb.ingress.kubernetes.io/subnets" = join(",", var.subnet_ids)
        
        # ============================================
        # External DNS Configuration (if enabled)
        # ============================================
      },
      # Add External DNS annotation if External DNS is enabled
      var.install_external_dns ? {
        "external-dns.alpha.kubernetes.io/hostname" = local.argocd_fqdn
      } : {},
      # Add custom ALB name if specified (only on first ingress in group)
      var.shared_alb_load_balancer_name != "" && local.argocd_alb_group_order == "5" ? {
        "alb.ingress.kubernetes.io/load-balancer-name" = var.shared_alb_load_balancer_name
      } : {},
      # Add ALB tags if specified (only on first ingress in group)
      var.shared_alb_tags != "" && local.argocd_alb_group_order == "5" ? {
        "alb.ingress.kubernetes.io/tags" = var.shared_alb_tags
      } : {},
      # Additional custom annotations
      var.argocd_ingress_annotations
    )

    labels = {
      "app.kubernetes.io/name"      = "argocd-server"
      "app.kubernetes.io/component" = "server"
    }
  }

  spec {
    ingress_class_name = "alb"

    # Single rule for both UI and gRPC-Web traffic
    rule {
      host = local.argocd_fqdn

      http {
        path {
          path      = "/"
          path_type = "Prefix"

          backend {
            service {
              name = "argocd-server"
              port {
                number = 80
              }
            }
          }
        }
      }
    }

    # TLS configuration (managed by ALB)
    tls {
      hosts = [local.argocd_fqdn]
    }
  }

  timeouts {
    create = "10m"
    delete = "10m"
  }

  depends_on = [
    helm_release.aws_load_balancer_controller,
    aws_acm_certificate_validation.cluster_wildcard,
    aws_iam_role_policy_attachment.aws_load_balancer_controller,
    time_sleep.wait_for_iam_propagation,
    # Wait for External DNS if it's being installed
    helm_release.external_dns
  ]
}

# ============================================================================
# ArgoCD Server Configuration for Ingress
# ============================================================================

# Update ArgoCD ConfigMap to work with ALB ingress
resource "null_resource" "update_argocd_config" {
  count = var.install_argocd && var.argocd_create_ingress ? 1 : 0

  triggers = {
    argocd_url = local.argocd_fqdn
  }

  provisioner "local-exec" {
    command = <<-EOT
      # Configure ArgoCD to run in insecure mode (ALB terminates TLS)
      kubectl patch configmap argocd-cmd-params-cm -n ${var.argocd_namespace} \
        --type merge \
        -p '{"data":{"server.insecure":"true"}}'
      
      # Restart ArgoCD server to apply changes
      kubectl rollout restart deployment argocd-server -n ${var.argocd_namespace}
      
      # Wait for rollout to complete
      kubectl rollout status deployment argocd-server -n ${var.argocd_namespace} --timeout=300s
    EOT
  }

  depends_on = [
    helm_release.argocd,
    kubernetes_ingress_v1.argocd
  ]
}

# ============================================================================
# Note: Route53 Records Managed by External DNS
# ============================================================================

# When External DNS is enabled, it will automatically create Route53 records
# based on the external-dns.alpha.kubernetes.io/hostname annotation
# 
# DNS Record Management:
# - If install_external_dns = true:
#     External DNS creates/updates/deletes A record for ArgoCD automatically
# - If install_external_dns = false:
#     You must manually create Route53 record pointing to ALB
# 
# External DNS will:
# 1. Detect the ingress with external-dns annotation
# 2. Wait for ALB to be provisioned (shared ALB may already exist)
# 3. Create A record: argocd.example.com -> ALB hostname (ALIAS)
# 4. Create TXT record for ownership tracking
# 5. Update record if ALB changes
# 6. Delete record if ingress is removed (if policy = "sync")
# 
# To view External DNS logs:
#   kubectl logs -n external-dns -l app.kubernetes.io/name=external-dns --follow
# 
# To manually create Route53 record (if External DNS not used):
#   1. Get ALB hostname from ingress status
#   2. Create A record (ALIAS) in Route53 pointing to ALB