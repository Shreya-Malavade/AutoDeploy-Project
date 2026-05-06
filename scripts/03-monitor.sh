#!/usr/bin/env bash
# ============================================================================
# 03-monitor.sh — Health-check the deployed app every 60 seconds and
# publish an SNS alert if it goes down.
#
# How it works:
#   - Every 60 seconds, hit http://EC2_HOST:8080/health.
#   - If the response is HTTP 200, the app is healthy → log and continue.
#   - If it fails (timeout, connection refused, non-200), publish to SNS.
#   - Use a "state" variable so we only alert on the *transition* from
#     UP → DOWN. Otherwise we'd spam your inbox every minute the app is down.
#   - When the app recovers, also send a "RECOVERED" notice.
#
# Run it in the foreground while you watch:
#   ./scripts/03-monitor.sh
#
# Or run it as a background daemon:
#   nohup ./scripts/03-monitor.sh > monitor.log 2>&1 &
# ============================================================================

set -uo pipefail
# Note: NOT using -e here. We want the loop to keep running even if a
# single curl call fails — that's the whole point of monitoring.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../config.env"

if [[ -z "${EC2_HOST:-}" ]]; then
  echo "ERROR: EC2_HOST is empty. Edit config.env first."
  exit 1
fi

# Look up the SNS topic ARN by name. create-topic is idempotent and returns
# the existing ARN, so this works even though we made the topic earlier.
TOPIC_ARN=$(aws sns create-topic \
              --name "$SNS_TOPIC_NAME" \
              --region "$AWS_REGION" \
              --output text \
              --query 'TopicArn')

HEALTH_URL="http://${EC2_HOST}:${APP_PORT}/health"
CHECK_INTERVAL=60        # seconds between checks
TIMEOUT=5                # seconds before curl gives up

# Track the last known state so we only alert on changes.
# Start as "UNKNOWN" so the first check always logs its result.
LAST_STATE="UNKNOWN"

echo "==> Monitoring $HEALTH_URL every ${CHECK_INTERVAL}s"
echo "    Alerts go to SNS topic: $TOPIC_ARN"
echo ""

# Helper: publish a message to SNS. $1 is the subject, $2 is the body.
send_alert() {
  local subject="$1"
  local message="$2"
  echo "    [$(date '+%H:%M:%S')] -> Sending SNS: $subject"
  aws sns publish \
      --topic-arn "$TOPIC_ARN" \
      --subject "$subject" \
      --message "$message" \
      --region "$AWS_REGION" >/dev/null \
    || echo "    WARNING: SNS publish failed"
}

# Infinite loop — Ctrl+C to stop.
while true; do
  TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')

  # `curl -f` makes curl fail (non-zero exit) on HTTP 4xx/5xx.
  # `--max-time` caps the whole request so a hung server doesn't block us.
  # We send output to /dev/null because we only care about the exit code.
  if curl -fsS --max-time "$TIMEOUT" "$HEALTH_URL" >/dev/null 2>&1; then
    CURRENT_STATE="UP"
    echo "[$TIMESTAMP] ✅ UP"

    # Transition: was DOWN, now UP — send a recovery notice.
    if [[ "$LAST_STATE" == "DOWN" ]]; then
      send_alert \
        "[RECOVERED] hello-devops is back up" \
        "The hello-devops app at $HEALTH_URL is responding again as of $TIMESTAMP."
    fi
  else
    CURRENT_STATE="DOWN"
    echo "[$TIMESTAMP] ❌ DOWN"

    # Transition: was UP (or unknown), now DOWN — send a down alert.
    # We deliberately don't alert if it's been DOWN for multiple checks in a row,
    # to avoid email spam.
    if [[ "$LAST_STATE" != "DOWN" ]]; then
      send_alert \
        "[ALERT] hello-devops is DOWN" \
        "Health check failed for $HEALTH_URL at $TIMESTAMP.
The app stopped responding. Investigate the EC2 instance and container."
    fi
  fi

  LAST_STATE="$CURRENT_STATE"
  sleep "$CHECK_INTERVAL"
done
