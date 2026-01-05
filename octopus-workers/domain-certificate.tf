# Domain and Certificate Management
# Centralized configuration for cluster domain and wildcard certificate
# This serves as the foundation for all ingresses in the cluster

# ============================================================================
# Route53 Hosted Zone Configuration
# ============================================================================

# Option 1: Create new subdomain hosted zone (cluster-specific)
resource "aws_route53_zone" "cluster_domain" {
  count = var.create_cluster_domain ? 1 : 0

  name    = local.cluster_fqdn
  comment = "Managed by Terraform for EKS cluster: ${local.cluster_name}"

  tags = merge(
    local.common_tags,
    {
      Name        = local.cluster_fqdn
      ClusterName = local.cluster_name
      Type        = "Cluster-specific"
    }
  )
}

# Create NS record in parent zone for delegation (if parent zone provided)
resource "aws_route53_record" "cluster_domain_ns" {
  count = var.create_cluster_domain && var.parent_zone_id != "" ? 1 : 0

  zone_id = var.parent_zone_id
  name    = local.cluster_fqdn
  type    = "NS"
  ttl     = 300

  records = aws_route53_zone.cluster_domain[0].name_servers

  depends_on = [aws_route53_zone.cluster_domain]
}

# Option 2: Use existing hosted zone
data "aws_route53_zone" "existing" {
  count = var.create_cluster_domain ? 0 : 1

  name         = var.cluster_domain_name
  private_zone = false
}

# ============================================================================
# Local Variables for Domain Configuration
# ============================================================================

locals {
  # Determine base domain for cluster
  # If cluster_subdomain is set: {subdomain}.{base_domain}
  # Otherwise: {cluster_name}.{base_domain}
  # Example: voting-app.example.com or dev.example.com
  cluster_fqdn = var.cluster_subdomain != "" ? (
    "${var.cluster_subdomain}.${var.base_domain}"
  ) : (
    var.cluster_domain_name != "" ? var.cluster_domain_name : "${local.cluster_name}.${var.base_domain}"
  )

  # Determine which Route53 zone to use
  route53_zone_id = var.create_cluster_domain ? (
    aws_route53_zone.cluster_domain[0].zone_id
  ) : (
    data.aws_route53_zone.existing[0].zone_id
  )

  route53_zone_name = var.create_cluster_domain ? (
    aws_route53_zone.cluster_domain[0].name
  ) : (
    data.aws_route53_zone.existing[0].name
  )

  # Wildcard domain for certificate
  wildcard_domain = "*.${local.cluster_fqdn}"

  # Certificate subject alternative names
  cert_san_domains = concat(
    [local.cluster_fqdn],  # Include root domain
    var.additional_cert_domains
  )
}

# ============================================================================
# ACM Wildcard Certificate
# ============================================================================

resource "aws_acm_certificate" "cluster_wildcard" {
  count = var.create_cluster_certificate ? 1 : 0

  domain_name               = local.wildcard_domain
  subject_alternative_names = local.cert_san_domains
  validation_method         = "DNS"

  tags = merge(
    local.common_tags,
    {
      Name        = "${local.cluster_fqdn}-wildcard"
      Domain      = local.wildcard_domain
      ClusterName = local.cluster_name
      Scope       = "Cluster-wide"
    }
  )

  lifecycle {
    create_before_destroy = true
  }
}

# DNS validation records for certificate
resource "aws_route53_record" "cert_validation" {
  for_each = var.create_cluster_certificate ? {
    for dvo in aws_acm_certificate.cluster_wildcard[0].domain_validation_options : dvo.domain_name => {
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
  zone_id         = local.route53_zone_id
}

# Wait for certificate validation
resource "aws_acm_certificate_validation" "cluster_wildcard" {
  count = var.create_cluster_certificate ? 1 : 0

  certificate_arn         = aws_acm_certificate.cluster_wildcard[0].arn
  validation_record_fqdns = [for record in aws_route53_record.cert_validation : record.fqdn]

  timeouts {
    create = "15m"
  }
}

# ============================================================================
# Cluster Certificate Configuration Locals
# ============================================================================

locals {
  # Certificate ARN to use throughout the cluster
  # Priority: existing_certificate_arn > created certificate > none
  cluster_certificate_arn = var.existing_cluster_certificate_arn != "" ? (
    var.existing_cluster_certificate_arn
  ) : (
    var.create_cluster_certificate ? aws_acm_certificate.cluster_wildcard[0].arn : ""
  )

  # Shared ALB group name - centralized configuration
  cluster_alb_group_name = var.shared_alb_group_name != "" ? (
    var.shared_alb_group_name
  ) : (
    "${local.cluster_name}-shared-alb"
  )

  # Shared ALB scheme
  cluster_alb_scheme = var.shared_alb_scheme

  # Shared ALB tags (if specified)
  cluster_alb_tags = var.shared_alb_tags != "" ? var.shared_alb_tags : ""

  # Shared ALB custom name (if specified)
  cluster_alb_name = var.shared_alb_load_balancer_name != "" ? var.shared_alb_load_balancer_name : ""

  # ============================================================================
  # Additional locals for argocd-ingress.tf compatibility
  # ============================================================================
  
  shared_alb_group_name  = local.cluster_alb_group_name
  shared_alb_cert_arn    = local.cluster_certificate_arn
  argocd_alb_group_order = var.argocd_alb_group_order
}

# ============================================================================
# Generated Configuration Files
# ============================================================================

# Ingress template file
resource "local_file" "ingress_template" {
  count = var.create_ingress_templates ? 1 : 0

  content = templatefile("${path.module}/ingress-template.tpl", {
    cluster_name         = local.cluster_name
    cluster_fqdn         = local.cluster_fqdn
    wildcard_domain      = local.wildcard_domain
    certificate_arn      = local.cluster_certificate_arn
    alb_group_name       = local.cluster_alb_group_name
    alb_scheme           = local.cluster_alb_scheme
    alb_name             = local.cluster_alb_name
    alb_tags             = local.cluster_alb_tags
    external_dns_enabled = var.install_external_dns
  })

  filename        = "${path.module}/ingress-template-${local.cluster_name}.yaml"
  file_permission = "0644"

  depends_on = [
    aws_acm_certificate_validation.cluster_wildcard
  ]
}

# Helm values template file
resource "local_file" "helm_shared_values" {
  count = var.create_ingress_templates ? 1 : 0

  content = templatefile("${path.module}/cluster-domain-config.tpl", {
    cluster_name         = local.cluster_name
    aws_region           = var.aws_region
    aws_account_id       = var.aws_account_id
    cluster_fqdn         = local.cluster_fqdn
    wildcard_domain      = local.wildcard_domain
    zone_id              = local.route53_zone_id
    zone_name            = local.route53_zone_name
    certificate_arn      = local.cluster_certificate_arn
    alb_group_name       = local.cluster_alb_group_name
    alb_scheme           = local.cluster_alb_scheme
    alb_name             = local.cluster_alb_name
    alb_tags             = local.cluster_alb_tags
    external_dns         = var.install_external_dns
  })

  filename        = "${path.module}/helm-shared-alb-values-${local.cluster_name}.yaml"
  file_permission = "0644"

  depends_on = [
    aws_acm_certificate_validation.cluster_wildcard
  ]
}

# Cluster configuration summary file
resource "local_file" "cluster_domain_config" {
  count = var.create_ingress_templates ? 1 : 0

  content = templatefile("${path.module}/cluster-domain-config.tpl", {
    cluster_name         = local.cluster_name
    aws_region           = var.aws_region
    aws_account_id       = var.aws_account_id
    cluster_fqdn         = local.cluster_fqdn
    wildcard_domain      = local.wildcard_domain
    zone_id              = local.route53_zone_id
    zone_name            = local.route53_zone_name
    certificate_arn      = local.cluster_certificate_arn
    alb_group_name       = local.cluster_alb_group_name
    alb_scheme           = local.cluster_alb_scheme
    alb_name             = local.cluster_alb_name
    alb_tags             = local.cluster_alb_tags
    external_dns         = var.install_external_dns
  })

  filename        = "${path.module}/cluster-domain-config-${local.cluster_name}.txt"
  file_permission = "0644"

  depends_on = [
    aws_acm_certificate_validation.cluster_wildcard
  ]
}