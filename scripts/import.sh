#!/usr/bin/env bash
# Использовать только на одноразовом стенде, созданном bootstrap.sh.
set -euo pipefail
dir=/var/opt/jfrog/artifactory/etc/artifactory
base="$dir/artifactory.repository.config"
for i in {1..20}; do
  if docker compose exec -T artifactory grep -q 'docker' "$base.latest.json"; then break; fi
  sleep 3
done
docker compose exec -T artifactory cat "$base.latest.json" |
  python3 scripts/repositories.py |
  docker compose exec -T --user 1030:1030 artifactory sh -ec "cat > $base.import.json"
docker compose restart artifactory
