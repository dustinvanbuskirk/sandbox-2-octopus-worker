# Output values for the Octopus Workers deployment
# These outputs can be used by other Terraform configurations or for reference

# ============================================================================
# EKS Cluster Outputs
# ============================================================================

output "eks_cluster_name" {
  description = "Name of the EKS cluster"
  value       = local.cluster_name
}

output "eks_cluster_endpoint" {
  description = "Endpoint for EKS cluster API server"
  value       = local.cluster_endpoint
}

output "eks_cluster_version" {
  description = "Kubernetes version of the EKS cluster"
  value       = var.create_eks_cluster ? module.eks[0].cluster_version : "N/A - using existing cluster"
}

output "eks_cluster_security_group_id" {
  description = "Security group ID attached to the EKS cluster"
  value       = var.create_eks_cluster ? module.eks[0].cluster_security_group_id : "N/A"
}

# ============================================================================
# EKS OIDC Provider Outputs
# ============================================================================

output "eks_oidc_provider_arn" {
  description = "ARN of the OIDC provider for the EKS cluster (for IRSA)"
  value       = local.oidc_provider_arn
}

output "eks_oidc_provider" {
  description = "OIDC provider URL without https:// prefix (for trust policy conditions)"
  value       = local.oidc_provider
}

output "eks_oidc_issuer_url" {
  description = "Full OIDC issuer URL (with https://) for the EKS cluster"
  value       = local.oidc_issuer_url
}

output "eks_oidc_thumbprint" {
  description = "OIDC provider thumbprint for verification"
  value       = local.oidc_thumbprint
}

output "oidc_provider_details" {
  description = "Detailed OIDC provider information for verification"
  value = {
    provider_url         = local.oidc_provider
    provider_arn         = local.oidc_provider_arn
    issuer_url           = local.oidc_issuer_url
    thumbprint           = local.oidc_thumbprint
    client_id_list       = ["sts.amazonaws.com"]
    created_by_terraform = var.create_eks_cluster ? true : var.create_oidc_provider_for_existing
    validated            = var.create_eks_cluster ? try(data.aws_iam_openid_connect_provider.cluster_verify[0].arn != "", false) : false
  }
}

# ============================================================================
# Octopus OIDC Provider Outputs
# ============================================================================

output "octopus_oidc_provider" {
  description = "Octopus OIDC provider URL (trimmed, without https://)"
  value       = replace(var.octopus_server_url, "https://", "")
}

output "octopus_oidc_provider_arn" {
  description = "ARN format for Octopus OIDC provider (use this in AWS IAM trust policies)"
  value       = "arn:aws:iam::${var.aws_account_id}:oidc-provider/${replace(var.octopus_server_url, "https://", "")}"
}

# ============================================================================
# IAM Trust Policy Outputs
# ============================================================================

output "complete_trust_policy_example" {
  description = "Complete trust policy combining both EKS and Octopus OIDC providers - use this for your ECS deployment role"
  value = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Federated = "arn:aws:iam::${var.aws_account_id}:oidc-provider/${replace(var.octopus_server_url, "https://", "")}"
        }
        Action = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringEquals = {
            "${replace(var.octopus_server_url, "https://", "")}:aud" = replace(var.octopus_server_url, "https://", "")
          }
          StringLike = {
            "${replace(var.octopus_server_url, "https://", "")}:sub" = "*"
          }
        }
      },
      {
        Effect = "Allow"
        Principal = {
          Federated = local.oidc_provider_arn
        }
        Action = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringEquals = {
            "${local.oidc_provider}:sub" = "system:serviceaccount:octopus-workers:octopus-agent-scripts"
            "${local.oidc_provider}:aud" = "sts.amazonaws.com"
          }
        }
      }
    ]
  })
}

output "octopus_trust_policy_statement" {
  description = "Octopus OIDC trust policy statement only (add this to your ECS deployment role)"
  value = jsonencode({
    Effect = "Allow"
    Principal = {
      Federated = "arn:aws:iam::${var.aws_account_id}:oidc-provider/${replace(var.octopus_server_url, "https://", "")}"
    }
    Action = "sts:AssumeRoleWithWebIdentity"
    Condition = {
      StringEquals = {
        "${replace(var.octopus_server_url, "https://", "")}:aud" = replace(var.octopus_server_url, "https://", "")
      }
      StringLike = {
        "${replace(var.octopus_server_url, "https://", "")}:sub" = "*"
      }
    }
  })
}

output "eks_trust_policy_statement" {
  description = "EKS OIDC trust policy statement for worker service account (add this to your ECS deployment role)"
  value = jsonencode({
    Effect = "Allow"
    Principal = {
      Federated = local.oidc_provider_arn
    }
    Action = "sts:AssumeRoleWithWebIdentity"
    Condition = {
      StringEquals = {
        "${local.oidc_provider}:sub" = "system:serviceaccount:octopus-workers:octopus-agent-scripts"
        "${local.oidc_provider}:aud" = "sts.amazonaws.com"
      }
    }
  })
}

output "oidc_trust_policy_json" {
  description = "Legacy output - use complete_trust_policy_example instead"
  value = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Federated = local.oidc_provider_arn
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${local.oidc_provider}:aud" = "sts.amazonaws.com"
        }
      }
    }]
  })
}

output "oidc_trust_policy_templates" {
  description = "Trust policy templates for various IRSA use cases"
  value = {
    # Template 1: Basic service account trust policy
    basic_service_account = jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Effect = "Allow"
        Principal = {
          Federated = local.oidc_provider_arn
        }
        Action = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringEquals = {
            "${local.oidc_provider}:sub" = "system:serviceaccount:NAMESPACE:SERVICE_ACCOUNT_NAME"
            "${local.oidc_provider}:aud" = "sts.amazonaws.com"
          }
        }
      }]
    })

    # Template 2: Multiple service accounts
    multiple_service_accounts = jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Effect = "Allow"
        Principal = {
          Federated = local.oidc_provider_arn
        }
        Action = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringLike = {
            "${local.oidc_provider}:sub" = [
              "system:serviceaccount:NAMESPACE1:SERVICE_ACCOUNT1",
              "system:serviceaccount:NAMESPACE2:SERVICE_ACCOUNT2"
            ]
          }
          StringEquals = {
            "${local.oidc_provider}:aud" = "sts.amazonaws.com"
          }
        }
      }]
    })

    # Template 3: Wildcard namespace (use carefully)
    wildcard_namespace = jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Effect = "Allow"
        Principal = {
          Federated = local.oidc_provider_arn
        }
        Action = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringLike = {
            "${local.oidc_provider}:sub" = "system:serviceaccount:*:SERVICE_ACCOUNT_NAME"
          }
          StringEquals = {
            "${local.oidc_provider}:aud" = "sts.amazonaws.com"
          }
        }
      }]
    })

    # Template 4: Combined with Octopus OIDC (for ECS deployment role)
    combined_octopus_and_eks = jsonencode({
      Version = "2012-10-17"
      Statement = [
        {
          Effect = "Allow"
          Principal = {
            Federated = "arn:aws:iam::${var.aws_account_id}:oidc-provider/${replace(var.octopus_server_url, "https://", "")}"
          }
          Action = "sts:AssumeRoleWithWebIdentity"
          Condition = {
            StringEquals = {
              "${replace(var.octopus_server_url, "https://", "")}:aud" = replace(var.octopus_server_url, "https://", "")
            }
            StringLike = {
              "${replace(var.octopus_server_url, "https://", "")}:sub" = "*"
            }
          }
        },
        {
          Effect = "Allow"
          Principal = {
            Federated = local.oidc_provider_arn
          }
          Action = "sts:AssumeRoleWithWebIdentity"
          Condition = {
            StringEquals = {
              "${local.oidc_provider}:sub" = "system:serviceaccount:octopus-workers:octopus-agent-scripts"
              "${local.oidc_provider}:aud" = "sts.amazonaws.com"
            }
          }
        }
      ]
    })
  }
}

# ============================================================================
# IAM Role Outputs
# ============================================================================

output "worker_sa_role_arn" {
  description = "ARN of the IAM role for worker service account"
  value       = local.worker_sa_role_arn
}

output "worker_sa_role_name" {
  description = "Name of the IAM role for worker service account"
  value       = var.create_worker_sa_role ? aws_iam_role.octopus_worker_sa[0].name : "Using existing role"
}

# ============================================================================
# EFS Outputs
# ============================================================================

output "efs_file_system_id" {
  description = "ID of the EFS file system (if created)"
  value       = var.create_efs && var.install_nfs_csi_driver ? aws_efs_file_system.octopus_workers[0].id : ""
}

output "efs_dns_name" {
  description = "DNS name of the EFS file system (if created)"
  value       = var.create_efs && var.install_nfs_csi_driver ? aws_efs_file_system.octopus_workers[0].dns_name : ""
}

output "efs_access_point_id" {
  description = "ID of the EFS access point (if created)"
  value       = var.create_efs && var.install_nfs_csi_driver ? aws_efs_access_point.octopus_workers[0].id : ""
}

output "efs_security_group_id" {
  description = "Security group ID for EFS mount targets"
  value       = var.create_efs && var.install_nfs_csi_driver ? aws_security_group.efs[0].id : ""
}

output "nfs_server_used" {
  description = "NFS server address being used (created EFS or provided)"
  value       = var.nfs_server != "" ? var.nfs_server : (var.create_efs && var.install_nfs_csi_driver ? aws_efs_file_system.octopus_workers[0].dns_name : "Not configured")
}

# ============================================================================
# Storage Outputs
# ============================================================================

output "nfs_csi_driver_installed" {
  description = "Whether NFS CSI driver was installed"
  value       = var.install_nfs_csi_driver
}

output "nfs_storage_class_name" {
  description = "Name of the NFS StorageClass (if created)"
  value       = local.create_storage_class ? var.nfs_storage_class_name : ""
}

output "nfs_storage_class_is_default" {
  description = "Whether the NFS StorageClass is set as default"
  value       = local.create_storage_class ? var.nfs_storage_class_is_default : false
}

# ============================================================================
# Octopus Deploy Outputs
# ============================================================================

output "worker_pool_id" {
  description = "Octopus worker pool ID - use this in main deployment"
  value       = local.worker_pool_id
}

output "worker_pool_name" {
  description = "Name of the Octopus worker pool"
  value       = var.octopus_worker_pool_name
}

output "worker_pool_created_by_terraform" {
  description = "Whether the worker pool was created by this Terraform configuration"
  value       = var.create_worker_pool
}

output "octopus_space_id" {
  description = "Octopus space ID where resources were created"
  value       = local.space_id
}

output "oidc_account_name" {
  description = "Name of the OIDC account in Octopus - use this in main deployment"
  value       = var.oidc_account_name
}

# ============================================================================
# IRSA Configuration Helper Outputs
# ============================================================================

output "irsa_role_template" {
  description = "Template for creating additional IRSA roles for this cluster"
  value = {
    oidc_provider_arn = local.oidc_provider_arn
    oidc_provider     = local.oidc_provider
    example_trust_policy = {
      Version = "2012-10-17"
      Statement = [{
        Effect = "Allow"
        Principal = {
          Federated = local.oidc_provider_arn
        }
        Action = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringEquals = {
            "${local.oidc_provider}:sub" = "system:serviceaccount:NAMESPACE:SERVICE_ACCOUNT_NAME"
            "${local.oidc_provider}:aud" = "sts.amazonaws.com"
          }
        }
      }]
    }
  }
}

# ============================================================================
# Verification Commands
# ============================================================================

output "kubectl_config_command" {
  description = "Command to configure kubectl access to the cluster"
  value       = "aws eks update-kubeconfig --name ${local.cluster_name} --region ${var.aws_region}"
}

output "verify_workers" {
  description = "Command to verify worker pods are running"
  value       = "kubectl get pods -n octopus-workers"
}

output "verify_nodes" {
  description = "Command to view auto-provisioned nodes"
  value       = "kubectl get nodes"
}

output "verify_nfs_csi" {
  description = "Command to verify NFS CSI driver installation"
  value       = var.install_nfs_csi_driver ? "kubectl get pods -n kube-system -l app=csi-nfs-controller && kubectl get csidrivers" : "NFS CSI driver not installed"
}

output "verify_storage_class" {
  description = "Command to verify StorageClass"
  value       = local.create_storage_class ? "kubectl get storageclass ${var.nfs_storage_class_name}" : "NFS StorageClass not created"
}

output "verify_efs" {
  description = "Command to verify EFS file system"
  value       = var.create_efs && var.install_nfs_csi_driver ? "aws efs describe-file-systems --file-system-id ${aws_efs_file_system.octopus_workers[0].id}" : "EFS not created by Terraform"
}

output "verify_oidc" {
  description = "Command to verify OIDC provider"
  value       = "aws iam list-open-id-connect-providers | grep ${local.oidc_provider}"
}

output "verify_oidc_provider" {
  description = "Commands to verify OIDC provider is configured correctly"
  value = <<-EOT
    # 1. Verify OIDC provider exists in AWS
    aws iam get-open-id-connect-provider --open-id-connect-provider-arn ${local.oidc_provider_arn}
    
    # 2. List all OIDC providers in account
    aws iam list-open-id-connect-providers
    
    # 3. Verify EKS cluster OIDC issuer
    aws eks describe-cluster --name ${local.cluster_name} --region ${var.aws_region} \
      --query 'cluster.identity.oidc.issuer' --output text
    
    # 4. Compare thumbprints
    echo "Expected thumbprint: ${local.oidc_thumbprint}"
    aws iam get-open-id-connect-provider \
      --open-id-connect-provider-arn ${local.oidc_provider_arn} \
      --query 'ThumbprintList[0]' --output text
    
    # 5. Verify OIDC provider URL matches cluster
    CLUSTER_OIDC=$(aws eks describe-cluster --name ${local.cluster_name} --region ${var.aws_region} \
      --query 'cluster.identity.oidc.issuer' --output text | sed 's|https://||')
    echo "Cluster OIDC: $CLUSTER_OIDC"
    echo "Provider OIDC: ${local.oidc_provider}"
    if [ "$CLUSTER_OIDC" = "${local.oidc_provider}" ]; then
      echo "✓ OIDC configuration matches"
    else
      echo "✗ OIDC configuration mismatch"
    fi
  EOT
}

output "verify_oidc_detailed" {
  description = "Commands to verify OIDC provider configuration in detail"
  value       = <<-EOT
    # 1. List all OIDC providers and find yours
    aws iam list-open-id-connect-providers
    
    # 2. Get detailed OIDC provider information for EKS
    aws iam get-open-id-connect-provider --open-id-connect-provider-arn ${local.oidc_provider_arn}
    
    # 3. Check Octopus OIDC provider (if created in AWS)
    aws iam get-open-id-connect-provider --open-id-connect-provider-arn arn:aws:iam::${var.aws_account_id}:oidc-provider/${replace(var.octopus_server_url, "https://", "")}
    
    # 4. Verify the OIDC issuer matches the cluster
    aws eks describe-cluster --name ${local.cluster_name} --region ${var.aws_region} --query 'cluster.identity.oidc.issuer' --output text
    
    # 5. Check if service account has the correct annotation
    kubectl get sa octopus-worker -n octopus-workers -o jsonpath='{.metadata.annotations.eks\.amazonaws\.com/role-arn}'
    
    # 6. Verify the worker SA role trust policy
    aws iam get-role --role-name ${var.create_worker_sa_role ? aws_iam_role.octopus_worker_sa[0].name : "YOUR_ROLE_NAME"} --query 'Role.AssumeRolePolicyDocument'
    
    # 7. Verify your ECS deployment role trust policy includes BOTH OIDC providers
    aws iam get-role --role-name ${element(split("/", var.oidc_role_arn), length(split("/", var.oidc_role_arn)) - 1)} --query 'Role.AssumeRolePolicyDocument'
    
    # 8. Test IRSA by checking pod environment
    kubectl exec -n octopus-workers $$(kubectl get pod -n octopus-workers -l app=tentacle -o jsonpath='{.items[0].metadata.name}') -- env | grep AWS
  EOT
}

output "verify_irsa_connection" {
  description = "Step-by-step commands to verify IRSA (IAM Roles for Service Accounts) is working correctly"
  value       = <<-EOT
    #!/bin/bash
    # Step-by-step IRSA Verification Script
    
    echo "=========================================="
    echo "IRSA Verification for EKS Cluster"
    echo "=========================================="
    echo ""
    
    # Step 1: Verify EKS OIDC provider exists
    echo "Step 1: Checking EKS OIDC Provider..."
    echo "OIDC Provider ARN: ${local.oidc_provider_arn}"
    aws iam get-open-id-connect-provider --open-id-connect-provider-arn ${local.oidc_provider_arn} 2>/dev/null
    if [ $$? -eq 0 ]; then
        echo "✓ EKS OIDC Provider exists"
    else
        echo "✗ EKS OIDC Provider not found"
        exit 1
    fi
    echo ""
    
    # Step 2: Verify Octopus OIDC provider
    echo "Step 2: Checking Octopus OIDC Provider..."
    echo "Octopus OIDC Provider ARN: arn:aws:iam::${var.aws_account_id}:oidc-provider/${replace(var.octopus_server_url, "https://", "")}"
    aws iam get-open-id-connect-provider --open-id-connect-provider-arn arn:aws:iam::${var.aws_account_id}:oidc-provider/${replace(var.octopus_server_url, "https://", "")} 2>/dev/null
    if [ $$? -eq 0 ]; then
        echo "✓ Octopus OIDC Provider exists in AWS"
    else
        echo "⚠ Octopus OIDC Provider not found in AWS (this is normal - Octopus manages it)"
    fi
    echo ""
    
    # Step 3: Verify cluster OIDC issuer matches
    echo "Step 3: Verifying Cluster OIDC Issuer..."
    CLUSTER_OIDC=$$(aws eks describe-cluster --name ${local.cluster_name} --region ${var.aws_region} --query 'cluster.identity.oidc.issuer' --output text)
    echo "Cluster OIDC Issuer: $$CLUSTER_OIDC"
    echo "Expected OIDC Issuer: ${local.oidc_issuer_url}"
    if [ "$$CLUSTER_OIDC" = "${local.oidc_issuer_url}" ]; then
        echo "✓ OIDC Issuer matches"
    else
        echo "✗ OIDC Issuer mismatch"
        exit 1
    fi
    echo ""
    
    # Step 4: Check service account annotation
    echo "Step 4: Checking Service Account Annotation..."
    SA_ROLE=$$(kubectl get sa octopus-worker -n octopus-workers -o jsonpath='{.metadata.annotations.eks\.amazonaws\.com/role-arn}' 2>/dev/null)
    echo "Service Account Role ARN: $$SA_ROLE"
    echo "Expected Role ARN: ${local.worker_sa_role_arn}"
    if [ "$$SA_ROLE" = "${local.worker_sa_role_arn}" ]; then
        echo "✓ Service Account annotation correct"
    else
        echo "✗ Service Account annotation incorrect or missing"
    fi
    echo ""
    
    # Step 5: Verify IAM role trust policy
    echo "Step 5: Checking IAM Role Trust Policy..."
    %{if var.create_worker_sa_role}aws iam get-role --role-name ${aws_iam_role.octopus_worker_sa[0].name} --query 'Role.AssumeRolePolicyDocument'%{else}echo 'Role not created by Terraform - skipping'%{endif}
    echo ""
    
    # Step 6: Check ECS deployment role trust policy
    echo "Step 6: Checking ECS Deployment Role Trust Policy..."
    echo "This role MUST have BOTH Octopus and EKS OIDC providers in trust policy"
    aws iam get-role --role-name ${element(split("/", var.oidc_role_arn), length(split("/", var.oidc_role_arn)) - 1)} --query 'Role.AssumeRolePolicyDocument' | jq .
    echo ""
    
    # Step 7: Check if pods can assume the role
    echo "Step 7: Testing Pod AWS Credentials..."
    POD_NAME=$$(kubectl get pod -n octopus-workers -l app=tentacle -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
    if [ -z "$$POD_NAME" ]; then
        echo "✗ No worker pods found"
        exit 1
    fi
    echo "Testing with pod: $$POD_NAME"
    
    kubectl exec -n octopus-workers $$POD_NAME -- aws sts get-caller-identity 2>/dev/null
    if [ $$? -eq 0 ]; then
        echo "✓ Pod can assume IAM role"
    else
        echo "✗ Pod cannot assume IAM role"
        echo "Checking AWS environment variables in pod:"
        kubectl exec -n octopus-workers $$POD_NAME -- env | grep AWS
    fi
    echo ""
    
    # Step 8: Verify the assumed role details
    echo "Step 8: Verifying Environment Variables..."
    echo "AWS_ROLE_ARN:"
    kubectl exec -n octopus-workers $$POD_NAME -- sh -c 'echo $$AWS_ROLE_ARN' 2>/dev/null
    echo "AWS_WEB_IDENTITY_TOKEN_FILE:"
    kubectl exec -n octopus-workers $$POD_NAME -- sh -c 'echo $$AWS_WEB_IDENTITY_TOKEN_FILE' 2>/dev/null
    echo ""
    
    echo "=========================================="
    echo "IRSA Verification Complete"
    echo "=========================================="
  EOT
}

# ============================================================================
# Kubeconfig Output (Sensitive)
# ============================================================================

output "kubeconfig" {
  description = "Kubeconfig file content for cluster admin access"
  value       = <<-EOT
    apiVersion: v1
    kind: Config
    clusters:
    - cluster:
        certificate-authority-data: ${local.cluster_ca}
        server: ${local.cluster_endpoint}
      name: ${local.cluster_name}
    contexts:
    - context:
        cluster: ${local.cluster_name}
        user: cluster-admin
      name: ${local.cluster_name}
    current-context: ${local.cluster_name}
    users:
    - name: cluster-admin
      user:
        token: ${kubernetes_secret.cluster_admin_token.data["token"]}
  EOT
  sensitive   = true
}

output "kubeconfig_path" {
  description = "Path to the local kubeconfig file (cluster admin token)"
  value       = local_file.kubeconfig.filename
}

output "kubeconfig_aws_path" {
  description = "Path to the local kubeconfig file (AWS authentication)"
  value       = local_file.kubeconfig_aws.filename
}

output "kubeconfig_command" {
  description = "Command to use the generated kubeconfig file"
  value       = "export KUBECONFIG=${abspath(local_file.kubeconfig.filename)}"
}

output "kubeconfig_aws_command" {
  description = "Command to use the AWS-authenticated kubeconfig file"
  value       = "export KUBECONFIG=${abspath(local_file.kubeconfig_aws.filename)}"
}

# ============================================================================
# Summary Output
# ============================================================================

output "summary" {
  description = "Summary of deployed resources and next steps"
  value       = <<-EOT
    ==========================================
    Octopus Workers Deployment Summary
    ==========================================
    
    EKS Cluster:
    - Name: ${local.cluster_name}
    - Region: ${var.aws_region}
    - Version: ${var.create_eks_cluster ? module.eks[0].cluster_version : "Using existing cluster"}
    
    OIDC Configuration:
    ==========================================
    EKS OIDC Provider:
    - ARN: ${local.oidc_provider_arn}
    - Provider: ${local.oidc_provider}
    - Issuer: ${local.oidc_issuer_url}
    - Thumbprint: ${local.oidc_thumbprint}
    - Status: ${var.create_eks_cluster ? "✓ Created by EKS module" : "Using existing"}
    
    Octopus OIDC Provider:
    - URL: ${replace(var.octopus_server_url, "https://", "")}
    - ARN: arn:aws:iam::${var.aws_account_id}:oidc-provider/${replace(var.octopus_server_url, "https://", "")}
    
    Octopus Configuration:
    - Worker Pool: ${var.octopus_worker_pool_name} (ID: ${local.worker_pool_id})
      ${var.create_worker_pool ? "  Status: Managed by Terraform" : "  Status: Using existing (not managed)"}
    - Workers: ${var.octopus_worker_count} replicas
    - Space: ${var.octopus_space_name} (ID: ${local.space_id})
    - OIDC Account: ${var.oidc_account_name}
    
    IAM Configuration:
    - Worker SA Role: ${local.worker_sa_role_arn}
    - Target ECS Role: ${var.oidc_role_arn}
    
    Storage Configuration:
    %{if var.install_nfs_csi_driver}- NFS CSI Driver: Installed%{else}- NFS CSI Driver: Not installed%{endif}
    %{if var.create_efs && var.install_nfs_csi_driver}- EFS: ${aws_efs_file_system.octopus_workers[0].id}
      DNS: ${aws_efs_file_system.octopus_workers[0].dns_name}%{endif}
    %{if !var.create_efs && var.nfs_server != ""}- Using NFS Server: ${var.nfs_server}%{endif}
    %{if local.create_storage_class}- StorageClass: ${var.nfs_storage_class_name}%{if var.nfs_storage_class_is_default} (default)%{endif}%{endif}
    
    CRITICAL: Trust Policy Configuration
    ==========================================
    Your ECS deployment role (${var.oidc_role_arn}) MUST have BOTH 
    OIDC providers in its trust relationship for workers to function:
    
    1. Octopus OIDC: ${replace(var.octopus_server_url, "https://", "")}
    2. EKS OIDC: ${local.oidc_provider}
    
    View complete trust policy:
      terraform output -raw complete_trust_policy_example | jq .
    
    Or view individual statements:
      terraform output -raw octopus_trust_policy_statement | jq .
      terraform output -raw eks_trust_policy_statement | jq .
    
    Apply this trust policy to your ECS deployment role in AWS IAM Console
    or via AWS CLI/Terraform.
    
    Next Steps:
    ==========================================
    1. UPDATE ECS DEPLOYMENT ROLE TRUST POLICY (REQUIRED):
       The role ${var.oidc_role_arn} needs both OIDC providers.
       Get the complete policy:
         terraform output -raw complete_trust_policy_example
    
    2. Verify OIDC provider configuration:
       terraform output -raw verify_oidc_provider | bash
    
    3. Configure kubectl:
       export KUBECONFIG=${abspath(local_file.kubeconfig.filename)}
       
       Or use AWS authentication:
       export KUBECONFIG=${abspath(local_file.kubeconfig_aws.filename)}
       
       Or use AWS CLI:
       aws eks update-kubeconfig --name ${local.cluster_name} --region ${var.aws_region}
    
    4. Verify workers are running:
       kubectl get pods -n octopus-workers
    %{if var.install_nfs_csi_driver}
    
    5. Check NFS CSI driver:
       kubectl get pods -n kube-system -l app=csi-nfs-controller%{endif}
    %{if local.create_storage_class}
    
    6. Verify StorageClass:
       kubectl get storageclass ${var.nfs_storage_class_name}%{endif}
    %{if var.create_efs && var.install_nfs_csi_driver}
    
    7. Check EFS file system:
       aws efs describe-file-systems --file-system-id ${aws_efs_file_system.octopus_workers[0].id}%{endif}
    
    8. View auto-provisioned nodes:
       kubectl get nodes
    
    9. Verify OIDC providers:
       aws iam list-open-id-connect-providers
    
    10. Run full IRSA verification:
        terraform output -raw verify_irsa_connection | bash
    
    11. Verify in Octopus UI:
        Infrastructure -> Workers
    
    For Main ECS Deployment:
    ==========================================
    Add to your main deployment terraform.tfvars:
      octopus_worker_pool_id   = "${local.worker_pool_id}"
      octopus_aws_account_name = "${var.oidc_account_name}"
    
    For Creating Additional IRSA Roles:
    ==========================================
    Use these values in your IAM role trust policy:
      EKS OIDC Provider ARN: ${local.oidc_provider_arn}
      EKS OIDC Provider: ${local.oidc_provider}
      
    Example trust policy condition:
      "$${local.oidc_provider}:sub" = "system:serviceaccount:NAMESPACE:SA_NAME"
      "$${local.oidc_provider}:aud" = "sts.amazonaws.com"
    
    View trust policy templates:
      terraform output oidc_trust_policy_templates
  EOT
}