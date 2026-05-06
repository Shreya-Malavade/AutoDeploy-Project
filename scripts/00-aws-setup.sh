#!/usr/bin/env bash
# ============================================================================
# 00-aws-setup.sh — ONE-TIME AWS setup.
#
# Creates the ECR repository (where container images go) and the SNS topic
# (where down-alerts are sent), then subscribes your email to that topic.
#
# Run this once before doing anything else. Re-running is safe — it skips
# resources that already exist.
# ============================================================================

# `set -euo pipefail` is bash safety gear:
#   -e : exit immediately if any command fails
#   -u : error on undefined variables (catches typos)
#   -o pipefail : if any command in a pipeline fails, the whole pipeline fails
set -euo pipefail

# Load shared config (region, repo name, etc.) from config.env.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../config.env"

echo "==> Setting up AWS resources in region: $AWS_REGION"

# ----------------------------------------------------------------------------
# Step 1: Create the ECR repository.
# ECR (Elastic Container Registry) is AWS's private Docker registry.
# `|| true` on the create — if it already exists, AWS errors out and that's fine.
# ----------------------------------------------------------------------------
echo "==> Creating ECR repository '$ECR_REPO' (skipped if it already exists)"
aws ecr describe-repositories \
    --repository-names "$ECR_REPO" \
    --region "$AWS_REGION" >/dev/null 2>&1 \
  || aws ecr create-repository \
       --repository-name "$ECR_REPO" \
       --region "$AWS_REGION"

# ----------------------------------------------------------------------------
# Step 2: Create the SNS topic.
# SNS (Simple Notification Service) is AWS's pub/sub. Our monitor publishes
# to this topic when the app is down; subscribers (your email) get notified.
# `create-topic` is idempotent: it returns the existing topic ARN if present.
# ----------------------------------------------------------------------------
echo "==> Creating SNS topic '$SNS_TOPIC_NAME'"
TOPIC_ARN=$(aws sns create-topic \
              --name "$SNS_TOPIC_NAME" \
              --region "$AWS_REGION" \
              --output text \
              --query 'TopicArn')
echo "    Topic ARN: $TOPIC_ARN"

# ----------------------------------------------------------------------------
# Step 3: Subscribe your email to the topic.
# AWS will send a confirmation email — you must click the link before alerts
# start flowing. SNS won't double-subscribe the same email, so re-runs are safe.
# ----------------------------------------------------------------------------
echo "==> Subscribing $ALERT_EMAIL to alerts"
aws sns subscribe \
    --topic-arn "$TOPIC_ARN" \
    --protocol email \
    --notification-endpoint "$ALERT_EMAIL" \
    --region "$AWS_REGION" >/dev/null

echo ""
echo "✅ Setup complete."
echo "   Check $ALERT_EMAIL and click the SNS confirmation link."
echo "   Save this Topic ARN for the monitor script:"
echo "   $TOPIC_ARN"
