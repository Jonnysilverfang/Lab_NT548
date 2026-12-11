#!/usr/bin/env bash
set -euo pipefail

REGION="ap-southeast-1"
AZ="ap-southeast-1a"
STACK_NAME="nt548-lab1-cfn"
KEY_NAME="keylab1"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
BUCKET_NAME="${STACK_NAME}-templates-${ACCOUNT_ID}-${REGION}"
MY_IP="$(curl -s https://checkip.amazonaws.com)/32"

if ! aws s3api head-bucket --bucket "${BUCKET_NAME}" 2>/dev/null; then
  aws s3api create-bucket \
    --bucket "${BUCKET_NAME}" \
    --region "${REGION}" \
    --create-bucket-configuration LocationConstraint="${REGION}" >/dev/null
fi

if ! aws ec2 describe-key-pairs --key-names "${KEY_NAME}" --region "${REGION}" >/dev/null 2>&1; then
  aws ec2 create-key-pair \
    --key-name "${KEY_NAME}" \
    --region "${REGION}" \
    --query "KeyMaterial" \
    --output text > "${KEY_NAME}.pem"
  chmod 400 "${KEY_NAME}.pem"
fi

aws cloudformation package \
  --template-file root.yaml \
  --s3-bucket "${BUCKET_NAME}" \
  --output-template-file packaged.yaml \
  --region "${REGION}"

aws cloudformation deploy \
  --template-file packaged.yaml \
  --stack-name "${STACK_NAME}" \
  --region "${REGION}" \
  --parameter-overrides \
      AvailabilityZone="${AZ}" \
      AllowedSshCidr="${MY_IP}" \
      KeyName="${KEY_NAME}"

aws cloudformation describe-stacks \
  --stack-name "${STACK_NAME}" \
  --region "${REGION}" \
  --query "Stacks[0].Outputs[*].[OutputKey,OutputValue]" \
  --output table
