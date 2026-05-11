#!/bin/bash
set -e

PROJECT_ROOT=$(cd "$(dirname "$0")/.." && pwd)
source "$PROJECT_ROOT/.env" 2>/dev/null || true
NGINX_PORT=${NGINX_PORT:-80}
DEFAULT_TTL=${DEFAULT_TTL:-1800}
PORT_SUFFIX=$([ "$NGINX_PORT" = "80" ] && echo "" || echo ":$NGINX_PORT")

NAME=${1:-demo-app}
TTL=${2:-$DEFAULT_TTL}
ENV_ID="env-$(cat /dev/urandom | tr -dc 'a-z0-9' | fold -w 6 | head -n 1)"
CREATED_AT=$(date +%s)

echo "Creating environment $ENV_ID ($NAME) with TTL $TTL..."

# Create dedicated Docker network
NETWORK_NAME="sandbox-$ENV_ID"
docker network create "$NETWORK_NAME" > /dev/null

# Start app container
# For demo, using traefik/whoami or nginxdemos/hello
CONTAINER_NAME="sandbox-app-$ENV_ID"
docker run -d \
    --name "$CONTAINER_NAME" \
    --network "$NETWORK_NAME" \
    --label "sandbox.env=$ENV_ID" \
    nginxdemos/hello > /dev/null

# Add Nginx container to this new network so it can proxy
# (Nginx needs to be able to resolve $CONTAINER_NAME)
docker network connect "$NETWORK_NAME" sandbox-nginx > /dev/null 2>&1 || true

# Generate Nginx route
NGINX_CONF="nginx/conf.d/$ENV_ID.conf"
cat <<EOF > "$NGINX_CONF"
server {
    listen 80;
    server_name $ENV_ID.localhost;

    resolver 127.0.0.11 valid=30s;

    location / {
        set \$backend http://$CONTAINER_NAME:80;
        proxy_pass \$backend;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
    }
    
    location /health {
        set \$backend http://$CONTAINER_NAME:80/;
        proxy_pass \$backend;
    }
}
EOF

# Reload Nginx
docker exec sandbox-nginx nginx -s reload > /dev/null

# Write state atomically
STATE_FILE="envs/$ENV_ID.json"
TMP_FILE="envs/$ENV_ID.tmp"

cat <<EOF > "$TMP_FILE"
{
  "id": "$ENV_ID",
  "name": "$NAME",
  "created_at": $CREATED_AT,
  "ttl": $TTL,
  "status": "healthy",
  "container_id": "$CONTAINER_NAME",
  "network": "$NETWORK_NAME",
  "url": "http://$ENV_ID.localhost$PORT_SUFFIX"
}
EOF
mv "$TMP_FILE" "$STATE_FILE"

echo "Environment Created: $ENV_ID"
echo "URL: http://$ENV_ID.localhost$PORT_SUFFIX"
echo "TTL: $TTL seconds"
