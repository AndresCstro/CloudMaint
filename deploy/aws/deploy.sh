#!/usr/bin/env bash
set -Eeuo pipefail

# CloudMaint - Automated deployment
# Usage: bash deploy/aws/deploy.sh <commit-sha>

if [[ $# -ne 1 || ! "$1" =~ ^[0-9a-f]{40}$ ]]; then
    echo "ERROR: A valid 40-character commit SHA is required."
    exit 1
fi

export CLOUDMAINT_IMAGE_SHA="$1"

# Move to the repository root
PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$PROJECT_DIR"

echo "Deploying CloudMaint commit: $CLOUDMAINT_IMAGE_SHA"

# Check the configuration
if [[ ! -f .env ]]; then
    echo "ERROR: .env file not found."
    exit 1
fi

# Prevent database writes to the root filesystem
if ! mountpoint -q /data/cloudmaint; then
    echo "ERROR: Persistent EBS volume is not mounted."
    exit 1
fi

COMPOSE=(docker compose -f compose.aws.yaml)

"${COMPOSE[@]}" config --quiet

# Download both images before modifying running services
echo "Pulling application images..."
"${COMPOSE[@]}" pull asset-service incident-service

# Replace application containers without stopping databases
echo "Updating asset-service..."
"${COMPOSE[@]}" up -d --no-deps --force-recreate asset-service

echo "Updating incident-service..."
"${COMPOSE[@]}" up -d --no-deps --force-recreate incident-service

# Refresh Nginx upstream resolution
echo "Refreshing Nginx..."
"${COMPOSE[@]}" up -d --no-deps --force-recreate nginx

# Verify HTTP endpoints
for endpoint in /api/assets /api/incidents; do
    echo "Checking $endpoint..."

    SUCCESS=false

    for attempt in $(seq 1 30); do
        echo "Health check ${endpoint} - intento ${attempt}/30"
        if curl --fail --silent --show-error \
            --max-time 5 \
            "http://127.0.0.1:8082${endpoint}" > /dev/null 2>&1; then
            SUCCESS=true
            break
        fi

        sleep 3
    done

    if [[ "$SUCCESS" != "true" ]]; then
        echo "ERROR: Health check failed for $endpoint"
        exit 1
    fi
done

echo "CloudMaint deployment completed successfully."
echo "Version: $CLOUDMAINT_IMAGE_SHA"
