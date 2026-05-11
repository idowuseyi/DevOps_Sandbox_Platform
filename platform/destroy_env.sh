#!/bin/bash
set -e

ENV_ID=$1
if [ -z "$ENV_ID" ]; then
    echo "Usage: $0 <env-id>"
    exit 1
fi

echo "Destroying environment $ENV_ID..."

# Archive logs to logs/archived/$ENV_ID/
PROJECT_ROOT=$(cd "$(dirname "$0")/.." && pwd)
source "$PROJECT_ROOT/.env" 2>/dev/null || true
LOKI_PORT=${LOKI_PORT:-3100}

mkdir -p "logs/archived/$ENV_ID"
curl -s -G "http://localhost:$LOKI_PORT/loki/api/v1/query_range" --data-urlencode "query={env=\"$ENV_ID\"}" | jq -r '.data.result[].values[]? | .[1]' > "logs/archived/$ENV_ID/app.log" || true
if [ -d "logs/$ENV_ID" ]; then
    mv "logs/$ENV_ID"/* "logs/archived/$ENV_ID/" 2>/dev/null || true
    rm -rf "logs/$ENV_ID"
fi

# Stop and remove labeled containers
docker ps -a -q --filter "label=sandbox.env=$ENV_ID" | xargs -r docker rm -f > /dev/null

# Remove network connection from Nginx and then remove the network
docker network disconnect "sandbox-$ENV_ID" sandbox-nginx > /dev/null 2>&1 || true
docker network rm "sandbox-$ENV_ID" > /dev/null 2>&1 || true

# Delete Nginx config
NGINX_CONF="nginx/conf.d/$ENV_ID.conf"
if [ -f "$NGINX_CONF" ]; then
    rm -f "$NGINX_CONF"
    docker exec sandbox-nginx nginx -s reload > /dev/null 2>&1 || true
fi

# Delete state file
STATE_FILE="envs/$ENV_ID.json"
if [ -f "$STATE_FILE" ]; then
    rm -f "$STATE_FILE"
fi

echo "Environment $ENV_ID destroyed."
