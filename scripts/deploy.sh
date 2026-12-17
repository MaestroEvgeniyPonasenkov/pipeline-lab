#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export APP_VERSION=${1:?Usage: scripts/deploy.sh VERSION}
[[ $APP_VERSION =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
compose=(docker compose -f docker-compose.deploy.yml)
start=$SECONDS
"${compose[@]}" pull --quiet
"${compose[@]}" up -d --no-build --wait --wait-timeout 60
scripts/smoke.sh http://localhost:8080 "$APP_VERSION"
"${compose[@]}" ps
echo "Deploy $APP_VERSION: $((SECONDS-start)) s"
