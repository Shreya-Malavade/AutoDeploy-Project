#!/usr/bin/env bash
# ============================================================================
# 02-deploy-ec2.sh — Pull the latest image from ECR and run it on EC2.
#
# How it works:
#   We SSH into the EC2 instance and run a small remote script that:
#     1. Logs in to ECR (using the instance's IAM role).
#     2. Pulls the latest image.
#     3. Stops and removes any old container.
#     4. Starts a new container, mapping host port 8080 → container port 8080.
#     5. --restart=always tells podman to bring it back up if it crashes
#        or if the EC2 instance reboots.
#
# Prereqs on the EC2 instance (set up once when you launch it):
#   - podman installed (`sudo dnf install -y podman` on Amazon Linux 2023)
#   - aws CLI installed
#   - IAM role attached with permission to pull from ECR
#     (managed policy AmazonEC2ContainerRegistryReadOnly is enough)
#   - Security group allows inbound TCP 8080 from your IP / the world
# ============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../config.env"

# Sanity check: refuse to run if the user forgot to fill in EC2_HOST.
if [[ -z "${EC2_HOST:-}" ]]; then
  echo "ERROR: EC2_HOST is empty. Edit config.env and set the EC2 public DNS or IP."
  exit 1
fi

# Build the full ECR image URL the same way as in script 01.
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
ECR_URL="${ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"
IMAGE_FULL="${ECR_URL}/${ECR_REPO}:${IMAGE_TAG}"

echo "==> Deploying $IMAGE_FULL to $EC2_HOST"

# ----------------------------------------------------------------------------
# Run a heredoc script over SSH. Everything between <<REMOTE and REMOTE
# runs on the EC2 instance, not locally.
#
# We pass our local variables in via environment by exporting them on the
# remote shell line: `IMAGE=... AWS_REGION=... bash -s`.
# ----------------------------------------------------------------------------
ssh -i "$EC2_KEY" \
    -o StrictHostKeyChecking=accept-new \
    "${EC2_USER}@${EC2_HOST}" \
    "IMAGE='$IMAGE_FULL' AWS_REGION='$AWS_REGION' ECR_URL='$ECR_URL' APP_PORT='$APP_PORT' bash -s" <<'REMOTE'
set -euo pipefail

echo "    [remote] Logging podman in to ECR"
aws ecr get-login-password --region "$AWS_REGION" \
  | sudo podman login --username AWS --password-stdin "$ECR_URL"

echo "    [remote] Pulling latest image"
sudo podman pull "$IMAGE"

echo "    [remote] Stopping old container (if any)"
# `|| true` so we don't fail when this is the first deploy and nothing's running.
sudo podman stop hello-devops 2>/dev/null || true
sudo podman rm   hello-devops 2>/dev/null || true

echo "    [remote] Starting new container"
sudo podman run -d \
    --name hello-devops \
    --restart=always \
    -p "${APP_PORT}:${APP_PORT}" \
    "$IMAGE"

echo "    [remote] Container status:"
sudo podman ps --filter name=hello-devops
REMOTE

echo ""
echo "✅ Deployment complete."
echo "   Try it: curl http://$EC2_HOST:$APP_PORT/"
