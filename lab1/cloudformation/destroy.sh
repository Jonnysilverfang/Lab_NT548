#!/usr/bin/env bash
set -euo pipefail

REGION="ap-southeast-1"
STACK_NAME="nt548-lab1-cfn"
KEY_NAME="keylab1"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
BUCKET_NAME="${STACK_NAME}-templates-${ACCOUNT_ID}-${REGION}"

aws cloudformation delete-stack --stack-name "${STACK_NAME}" --region "${REGION}"
aws cloudformation wait stack-delete-complete --stack-name "${STACK_NAME}" --region "${REGION}"

aws ec2 delete-key-pair --key-name "${KEY_NAME}" --region "${REGION}" || true
rm -f "${KEY_NAME}.pem" packaged.yaml

aws s3 rb "s3://${BUCKET_NAME}" --force || true
