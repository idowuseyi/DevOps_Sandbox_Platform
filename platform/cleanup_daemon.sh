#!/bin/bash
echo "Cleanup daemon started..."
while true; do
  for f in envs/*.json; do
    if [ -f "$f" ]; then
      created_at=$(jq -r '.created_at' "$f")
      ttl=$(jq -r '.ttl' "$f")
      env_id=$(jq -r '.id' "$f")
      now=$(date +%s)
      if [ "$now" -gt "$((created_at + ttl))" ]; then
        echo "[$(date -u +"%Y-%m-%dT%H:%M:%SZ")] Destroying expired env $env_id" >> logs/cleanup.log
        bash platform/destroy_env.sh "$env_id" >> logs/cleanup.log 2>&1
      fi
    fi
  done
  sleep 60
done
