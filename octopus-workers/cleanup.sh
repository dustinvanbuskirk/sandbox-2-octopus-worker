#!/bin/bash

USER_NAME="dvb-pov-sandbox-1-github-actions-sandbox"
POLICY_NAME="dvb-pov-sandbox-1-github-actions-sandbox-ECRAccess"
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