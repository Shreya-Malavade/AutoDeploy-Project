#!/usr/bin/env bash
# ============================================================================
# run-all.sh — Convenience wrapper that runs the whole pipeline end-to-end.
#
# Order:
#   1. Build the image and push it to ECR.
#   2. Deploy it to EC2.
#   3. Start the health monitor in the foreground.
#
# Note: this assumes you've ALREADY run scripts/00-aws-setup.sh once and
# filled in EC2_HOST in config.env.
# ============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

"$SCRIPT_DIR/01-build-and-push.sh"
"$SCRIPT_DIR/02-deploy-ec2.sh"
"$SCRIPT_DIR/03-monitor.sh"
