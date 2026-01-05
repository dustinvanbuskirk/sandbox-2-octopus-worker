# ArgoCD ALB Ingress with Route53 and ACM
# Optional ingress configuration for external ArgoCD access

# ============================================================================
# Data Sources
# ============================================================================

# Get Route53 hosted zone
data "aws_route53_zone" "argocd" {
  count = var.install_argocd && var.argocd_create_ingress ? 1 : 0
  
  name         = var.argocd_route53_zone_name
  private_zone = false
}

# ============================================================================
# ACM Certificate
# ============================================================================

resource "aws_acm_certificate" "argocd" {
  count = var.install_argocd && var.argocd_create_ingress && var.argocd_create_certificate ? 1 : 0

  domain_name       = local.argocd_fqdn
  validation_method = "DNS"

  subject_alternative_names = var.argocd_certificate_san_domains

  tags = merge(
    local.common_tags,
    {
      Name = "${local.argocd_fqdn}-certificate"
    }
  )

  lifecycle {
    create_before_destroy = true
  }
}

# DNS validation records for ACM certificate
resource "aws_route53_record" "argocd_cert_validation" {
  for_each = var.install_argocd && var.argocd_create_ingress && var.argocd_create_certificate ? {
    for dvo in aws_acm_certificate.argocd[0].domain_validation_options : dvo.domain_name => {
      name   = dvo.resource_record_name
      record = dvo.resource_record_value
      type   = dvo.resource_record_type
    }
  } : {}

  allow_overwrite = true
  name            = each.value.name
  records         = [each.value.record]
  ttl             = 60
  type            = each.value.type
  zone_id         = data.aws_route53_zone.argocd[0].zone_id
}

# Wait for certificate validation
resource "aws_acm_certificate_validation" "argocd" {
  count = var.install_argocd && var.argocd_create_ingress && var.argocd_create_certificate ? 1 : 0

  certificate_arn         = aws_acm_certificate.argocd[0].arn
  validation_record_fqdns = [for record in aws_route53_record.argocd_cert_validation : record.fqdn]

  timeouts {
    create = "10m"
  }
}

# ============================================================================
# Local Variables
# ============================================================================

locals {
  # Construct FQDN for ArgoCD
  argocd_fqdn = var.install_argocd && var.argocd_create_ingress ? (
    var.argocd_ingress_subdomain != "" ? 
    "${var.argocd_ingress_subdomain}.${var.argocd_route53_zone_name}" : 
    var.argocd_route53_zone_name
  ) : ""

  # Determine certificate ARN to use
  argocd_certificate_arn = var.install_argocd && var.argocd_create_ingress ? (
    var.argocd_create_certificate ? 
    aws_acm_certificate.argocd[0].arn : 
    var.argocd_existing_certificate_arn
  ) : ""

  # ArgoCD URL for gateway (use ingress URL if ingress is enabled, otherwise use domain from variables)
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

# Note: AWS Load Balancer Controller must be installed in the cluster
# This is typically done via Helm or as an EKS add-on

# Check if AWS Load Balancer Controller should be installed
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

# Verify the IAM role has the required permissions
resource "null_resource" "verify_alb_controller_permissions" {
  count = var.install_argocd && var.argocd_create_ingress && var.argocd_install_alb_controller && var.argocd_create_alb_controller_role ? 1 : 0

  triggers = {
    role_name  = aws_iam_role.aws_load_balancer_controller[0].name
    policy_arn = local.alb_controller_policy_arn
  }

  provisioner "local-exec" {
    command = <<-EOT
      echo "Verifying ALB Controller IAM permissions..."
      echo "Role: ${self.triggers.role_name}"
      echo "Policy: ${self.triggers.policy_arn}"
      
      # List attached policies
      aws iam list-attached-role-policies --role-name ${self.triggers.role_name}
      
      echo "IAM permissions verified"
    EOT
  }

  depends_on = [
    aws_iam_role_policy_attachment.aws_load_balancer_controller,
    time_sleep.wait_for_iam_propagation
  ]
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

# Attach AWS managed policy for Load Balancer Controller
resource "aws_iam_role_policy_attachment" "aws_load_balancer_controller" {
  count = var.install_argocd && var.argocd_create_ingress && var.argocd_install_alb_controller && var.argocd_create_alb_controller_role ? 1 : 0

  policy_arn = local.alb_controller_policy_arn
  role       = aws_iam_role.aws_load_balancer_controller[0].name
}

# ============================================================================
# ArgoCD Ingress Resource
# ============================================================================

resource "kubernetes_ingress_v1" "argocd" {
  count = var.install_argocd && var.argocd_create_ingress ? 1 : 0

  metadata {
    name      = "argocd-server"
    namespace = var.argocd_namespace

    annotations = merge(
      {
        "alb.ingress.kubernetes.io/scheme"           = var.argocd_ingress_scheme
        "alb.ingress.kubernetes.io/target-type"      = "ip"
        "alb.ingress.kubernetes.io/backend-protocol" = "HTTP"
        "alb.ingress.kubernetes.io/certificate-arn"  = local.argocd_certificate_arn
        "alb.ingress.kubernetes.io/listen-ports"     = "[{\"HTTPS\":443}]"
        "alb.ingress.kubernetes.io/ssl-redirect"     = "443"
        "alb.ingress.kubernetes.io/healthcheck-path" = "/healthz"
        "alb.ingress.kubernetes.io/healthcheck-protocol" = "HTTP"
        "alb.ingress.kubernetes.io/healthcheck-port" = "traffic-port"
        "alb.ingress.kubernetes.io/success-codes"    = "200"
        # Explicitly specify subnets to avoid conflict with other cluster tags
        "alb.ingress.kubernetes.io/subnets"          = join(",", var.subnet_ids)
      },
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

    tls {
      hosts = [local.argocd_fqdn]
    }
  }

  timeouts {
    create = "10m"
    delete = "10m"
  }

  # Create ingress before Helm chart, destroy after Helm chart
  # This only depends on ALB controller and certificate, NOT on ArgoCD Helm release
  depends_on = [
    helm_release.aws_load_balancer_controller,
    aws_acm_certificate_validation.argocd,
    aws_iam_role_policy_attachment.aws_load_balancer_controller,
    time_sleep.wait_for_iam_propagation
  ]
}

# ============================================================================
# Route53 DNS Record for ArgoCD
# ============================================================================

# Wait for ALB to be provisioned - ALB controller can take 2-3 minutes
resource "time_sleep" "wait_for_alb" {
  count = var.install_argocd && var.argocd_create_ingress ? 1 : 0

  depends_on = [kubernetes_ingress_v1.argocd]

  create_duration = "300s"  # Increased to 5 minutes for ALB provisioning
}

# Get ALB hostname from ingress status with retry logic
data "kubernetes_ingress_v1" "argocd" {
  count = var.install_argocd && var.argocd_create_ingress ? 1 : 0

  metadata {
    name      = kubernetes_ingress_v1.argocd[0].metadata[0].name
    namespace = kubernetes_ingress_v1.argocd[0].metadata[0].namespace
  }

  depends_on = [
    time_sleep.wait_for_alb
  ]
}

# Create Route53 record pointing to ALB
resource "aws_route53_record" "argocd" {
  count = var.install_argocd && var.argocd_create_ingress && var.argocd_create_route53_record ? 1 : 0

  zone_id = data.aws_route53_zone.argocd[0].zone_id
  name    = local.argocd_fqdn
  type    = "A"

  alias {
    name                   = data.kubernetes_ingress_v1.argocd[0].status[0].load_balancer[0].ingress[0].hostname
    zone_id                = var.argocd_alb_hosted_zone_id
    evaluate_target_health = true
  }

  depends_on = [
    data.kubernetes_ingress_v1.argocd,
    time_sleep.wait_for_alb
  ]
}

# ============================================================================
# Update ArgoCD Server Configuration for Ingress
# ============================================================================

# Update ArgoCD ConfigMap to set the correct URL
resource "null_resource" "update_argocd_config" {
  count = var.install_argocd && var.argocd_create_ingress ? 1 : 0

  triggers = {
    argocd_url = local.argocd_fqdn
  }

  provisioner "local-exec" {
    command = <<-EOT
      kubectl patch configmap argocd-cmd-params-cm -n ${var.argocd_namespace} \
        --type merge \
        -p '{"data":{"server.insecure":"true"}}'
      
      kubectl rollout restart deployment argocd-server -n ${var.argocd_namespace}
    EOT
  }

  depends_on = [
    helm_release.argocd,
    kubernetes_ingress_v1.argocd,
    aws_route53_record.argocd
  ]
}