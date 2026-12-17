#!/usr/bin/env bash
# Для нового локального стенда после подтверждения EULA и настройки jf.
set -euo pipefail
create() {
  local key=$1 body=$2
  jf rt curl -fsS -XPUT "/api/repositories/$key" -H 'Content-Type: application/json' -d "$body"
}
create docker-ghcr '{"rclass":"remote","packageType":"docker","url":"https://ghcr.io","enableTokenAuthentication":true,"storeArtifactsLocally":true,"retrievalCachePeriodSecs":0}'
create docker '{"rclass":"virtual","packageType":"docker","repositories":["docker-ghcr"]}'
for repo in docker-staging-local docker-release-local; do
  create "$repo" '{"rclass":"local","packageType":"docker"}'
done
