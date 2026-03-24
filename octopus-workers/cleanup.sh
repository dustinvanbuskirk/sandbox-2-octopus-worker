#!/bin/bash
# cleanup.sh
# Helper script to import existing IAM resources into Terraform state.
#
# Usage: Run this from the octopus-workers directory when IAM resources
# already exist in AWS and need to be brought under Terraform management.
#
# The USER_NAME and POLICY_NAME values below follow the naming convention
# set by sandbox-ecr.tf:
#   User:   {eks_cluster_name}-{ecr_github_actions_user_name}
#   Policy: {eks_cluster_name}-{ecr_github_actions_user_name}-ECRAccess
#
# Update USER_NAME to match the value of eks_cluster_name in your
# terraform.tfvars (default: octopus-workers). See terraform.tfvars.example
# for the relevant variables:
#   eks_cluster_name             = "octopus-workers"
#   ecr_github_actions_user_name = "github-actions-sandbox"

USER_NAME="octopus-workers-github-actions-sandbox"
POLICY_NAME="octopus-workers-github-actions-sandbox-ECRAccess"
AWS_REGION="us-east-1"

echo "=== Importing IAM User ==="
terraform import 'aws_iam_user.github_actions[0]' $USER_NAME

echo ""
echo "=== Getting Policy ARN ==="
POLICY_ARN=$(aws iam list-policies --region $AWS_REGION --scope Local --query "Policies[?PolicyName==\`$POLICY_NAME\`].Arn" --output text)

if [ -z "$POLICY_ARN" ]; then
  echo "ERROR: Could not find policy $POLICY_NAME"
  exit 1
fi

echo "Found policy: $POLICY_ARN"

echo ""
echo "=== Importing IAM Policy ==="
terraform import 'aws_iam_policy.github_actions_ecr[0]' $POLICY_ARN

echo ""
echo "=== Getting Access Key ID ==="
ACCESS_KEY_ID=$(aws iam list-access-keys --region $AWS_REGION --user-name $USER_NAME --query 'AccessKeyMetadata[0].AccessKeyId' --output text)

if [ ! -z "$ACCESS_KEY_ID" ] && [ "$ACCESS_KEY_ID" != "None" ]; then
  echo "Found access key: $ACCESS_KEY_ID"
  echo ""
  echo "=== Importing Access Key ==="
  terraform import 'aws_iam_access_key.github_actions[0]' "${USER_NAME}:${ACCESS_KEY_ID}"
else
  echo "No access key found - Terraform will create one"
fi

echo ""
echo "=== Importing Policy Attachment ==="
terraform import 'aws_iam_user_policy_attachment.github_actions_ecr[0]' "${USER_NAME}/${POLICY_ARN}"

echo ""
echo "=== Import complete! Now run: terraform apply ==="