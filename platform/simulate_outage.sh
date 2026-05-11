#!/bin/bash
set -e

ENV=""
MODE=""

while [[ "$#" -gt 0 ]]; do
    case $1 in
        --env) ENV="$2"; shift ;;
        --mode) MODE="$2"; shift ;;
        *) echo "Unknown parameter: $1"; exit 1 ;;
    esac
    shift
done

if [ -z "$ENV" ] || [ -z "$MODE" ]; then
    echo "Usage: $0 --env <env-id> --mode <crash|pause|network|recover|stress>"
    exit 1
fi

if [[ "$ENV" == "sandbox-nginx" || "$ENV" == "sandbox-api" || "$ENV" == "sandbox-daemon" ]]; then
    echo "ERROR: Cannot target core infrastructure components."
    exit 1
fi

CONTAINER="sandbox-app-$ENV"
NETWORK="sandbox-$ENV"

echo "Simulating outage mode '$MODE' on environment '$ENV'..."

case $MODE in
    crash)
        docker kill "$CONTAINER" > /dev/null
        ;;
    pause)
        docker pause "$CONTAINER" > /dev/null
        ;;
    network)
        docker network disconnect "$NETWORK" "$CONTAINER" > /dev/null
        ;;
    recover)
        docker start "$CONTAINER" > /dev/null 2>&1 || true
        docker unpause "$CONTAINER" > /dev/null 2>&1 || true
        docker network connect "$NETWORK" "$CONTAINER" > /dev/null 2>&1 || true
        ;;
    stress)
        docker exec -d "$CONTAINER" sh -c "while true; do yes > /dev/null; done" > /dev/null 2>&1 || echo "Stress tool not found or failed."
        ;;
    *)
        echo "Unknown mode: $MODE"
        exit 1
        ;;
esac

echo "Outage simulation completed."
