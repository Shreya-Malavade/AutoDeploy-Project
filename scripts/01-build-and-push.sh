#!/usr/bin/env bash
# ============================================================================
# 01-build-and-push.sh — Build the container image with podman, then push
# it to AWS ECR.
#
# Steps:
#   1. Look up the ECR registry URL for this account.
#   2. Log podman in to that registry.
#   3. Build the image from app/Containerfile.
#   4. Tag it with the ECR URL.
#   5. Push it to ECR.
# ============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../config.env"

# ----------------------------------------------------------------------------
# Step 1: Get our AWS account ID. ECR URLs include the account ID, e.g.
#   123456789012.dkr.ecr.ap-south-1.amazonaws.com/hello-devops:latest
# ----------------------------------------------------------------------------
echo "==> Looking up AWS account ID"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
ECR_URL="${ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"
IMAGE_FULL="${ECR_URL}/${ECR_REPO}:${IMAGE_TAG}"
echo "    Image will be: $IMAGE_FULL"

# ----------------------------------------------------------------------------
# Step 2: Authenticate podman with ECR.
# `aws ecr get-login-password` prints a short-lived token (~12h). We pipe it
# straight into `podman login` so the password never lands on disk.
# ----------------------------------------------------------------------------
echo "==> Logging podman in to ECR"
aws ecr get-login-password --region "$AWS_REGION" \
  | podman login --username AWS --password-stdin "$ECR_URL"

# ----------------------------------------------------------------------------
# Step 3: Build the image from the Containerfile in ./app.
# -t tags the local image with a short name we can refer to in the next step.
# ----------------------------------------------------------------------------
echo "==> Building image with podman"
podman build \
    -t "${ECR_REPO}:${IMAGE_TAG}" \
    -f "$SCRIPT_DIR/../app/Containerfile" \
    "$SCRIPT_DIR/../app"

# ----------------------------------------------------------------------------
# Step 4: Add a second tag pointing to the ECR URL. Same image, two names.
# ----------------------------------------------------------------------------
echo "==> Tagging image for ECR"
podman tag "${ECR_REPO}:${IMAGE_TAG}" "$IMAGE_FULL"

# ----------------------------------------------------------------------------
# Step 5: Push to ECR. This uploads the image layers we don't already have
# in the registry; subsequent pushes are fast because layers are cached.
# ----------------------------------------------------------------------------
echo "==> Pushing to ECR"
podman push "$IMAGE_FULL"

echo ""
echo "✅ Build + push complete."
echo "   Image: $IMAGE_FULL"
