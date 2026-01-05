# Octopus Deploy Kubernetes Agent
# Deployment target agent with Kubernetes monitoring

# ============================================================================
# Kubernetes Namespace for Agent
# ============================================================================

resource "kubernetes_namespace" "octopus_agent" {
  count = var.install_octopus_agent ? 1 : 0

  metadata {
    name = var.octopus_agent_namespace
    labels = {
      name = var.octopus_agent_namespace
    }
  }
  
  depends_on = [
    null_resource.update_kubeconfig
  ]
}

# ============================================================================
# Service Account for Agent
# ============================================================================

resource "kubernetes_service_account" "octopus_agent" {
  count = var.install_octopus_agent ? 1 : 0

  metadata {
    name      = "octopus-agent"
    namespace = kubernetes_namespace.octopus_agent[0].metadata[0].name
    annotations = var.create_agent_sa_role ? {
      "eks.amazonaws.com/role-arn" = aws_iam_role.octopus_agent_sa[0].arn
    } : {}
  }
}

# ============================================================================
# IAM Role for Agent Service Account (IRSA) - Optional
# ============================================================================

resource "aws_iam_role" "octopus_agent_sa" {
  count = var.install_octopus_agent && var.create_agent_sa_role ? 1 : 0
  name  = var.agent_sa_role_name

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
          "${local.oidc_provider}:sub" = "system:serviceaccount:${var.octopus_agent_namespace}:octopus-agent"
          "${local.oidc_provider}:aud" = "sts.amazonaws.com"
        }
      }
    }]
  })

  tags = merge(
    local.common_tags,
    {
      Name = var.agent_sa_role_name
    }
  )
}

# Policy: Allow agent to assume deployment role - Optional
resource "aws_iam_policy" "agent_assume_deployment_role" {
  count = var.install_octopus_agent && var.create_agent_sa_role ? 1 : 0
  name  = "OctopusAgentAssumeDeploymentRole"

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

resource "aws_iam_role_policy_attachment" "agent_assume_deployment_role" {
  count      = var.install_octopus_agent && var.create_agent_sa_role ? 1 : 0
  role       = aws_iam_role.octopus_agent_sa[0].name
  policy_arn = aws_iam_policy.agent_assume_deployment_role[0].arn
}

# ============================================================================
# Deploy Octopus Kubernetes Agent
# ============================================================================

resource "helm_release" "octopus_agent" {
  count = var.install_octopus_agent ? 1 : 0

  name             = local.agent_name
  repository       = "oci://registry-1.docker.io"
  chart            = "octopusdeploy/kubernetes-agent"
  version          = "2.*.*"
  namespace        = kubernetes_namespace.octopus_agent[0].metadata[0].name
  create_namespace = false
  atomic           = false
  timeout          = 600

  # Use values to properly structure configuration
  values = [
    yamlencode({
      agent = {
        acceptEula           = "Y"
        name                 = local.agent_name
        serverApiKey         = var.octopus_api_key
        serverUrl            = var.octopus_server_url
        serverCommsAddresses = [var.octopus_polling_url]
        space                = var.octopus_space_name
        
        deploymentTarget = {
          enabled = true
          initial = {
            environments     = var.octopus_agent_environments
            tags             = var.octopus_agent_tags
            defaultNamespace = var.octopus_agent_default_namespace
          }
        }
        
        worker = {
          enabled = false
        }
      }
      
      kubernetesMonitor = {
        enabled = var.octopus_agent_k8s_monitor_enabled
        registration = var.octopus_agent_k8s_monitor_enabled ? {
          serverApiUrl      = var.octopus_server_url
          serverAccessToken = var.octopus_api_key
          spaceId           = local.space_id
          machineName       = local.agent_name
        } : {}
        monitor = var.octopus_agent_k8s_monitor_enabled ? {
          serverGrpcUrl = var.octopus_agent_k8s_monitor_grpc_url
        } : {}
      }
      
      serviceAccount = {
        create = false
        name   = kubernetes_service_account.octopus_agent[0].metadata[0].name
      }
      
      resources = {
        requests = {
          cpu    = var.octopus_agent_cpu_request
          memory = var.octopus_agent_memory_request
        }
        limits = {
          cpu    = var.octopus_agent_cpu_limit
          memory = var.octopus_agent_memory_limit
        }
      }
    })
  ]

  depends_on = [
    kubernetes_service_account.octopus_agent,
    helm_release.nfs_csi_driver
  ]
}

# ============================================================================
# Cleanup Octopus Agent on Destroy
# ============================================================================

resource "null_resource" "cleanup_octopus_agent" {
  count = var.install_octopus_agent ? 1 : 0

  triggers = {
    agent_name  = local.agent_name
    space_id    = local.space_id
    octopus_url = var.octopus_server_url
    api_key     = var.octopus_api_key
  }

  provisioner "local-exec" {
    when    = destroy
    command = <<-EOT
      echo "Attempting to deregister agent '${self.triggers.agent_name}' from Octopus Deploy..."
      
      # Get deployment target ID by name
      MACHINE_ID=$(curl -s -H "X-Octopus-ApiKey: ${self.triggers.api_key}" \
        "${self.triggers.octopus_url}/api/${self.triggers.space_id}/machines/all" | \
        jq -r '.[] | select(.Name=="${self.triggers.agent_name}") | .Id' | head -n 1)
      
      if [ -n "$MACHINE_ID" ] && [ "$MACHINE_ID" != "null" ]; then
        echo "Found deployment target ID: $MACHINE_ID"
        echo "Deleting deployment target from Octopus Deploy..."
        
        curl -X DELETE -H "X-Octopus-ApiKey: ${self.triggers.api_key}" \
          "${self.triggers.octopus_url}/api/${self.triggers.space_id}/machines/$MACHINE_ID"
        
        echo "Deployment target deregistered successfully"
      else
        echo "Deployment target '${self.triggers.agent_name}' not found in Octopus Deploy (may have been already deleted)"
      fi
    EOT
    on_failure = continue
  }

  depends_on = [
    helm_release.octopus_agent
  ]
}