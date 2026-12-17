#!/usr/bin/env bash
# Для нового локального стенда после подтверждения условий JFrog.
set -euo pipefail
api=http://localhost:8081/artifactory/api/repositories
: "${JCR_PASSWORD:?Set JCR_PASSWORD for the local registry}"
create() {
  local key=$1 body=$2
  echo "Creating $key"
  curl --fail-with-body -sS -u "admin:$JCR_PASSWORD" -X PUT \
    -H 'Content-Type: application/json' --data-binary @- "$api/$key" \
    <<< "$(jq -c --arg key "$key" '. + {key:$key,packageType:"docker"}' <<< "$body")"
  echo
}
remote='{"rclass":"remote","url":"https://ghcr.io","enableTokenAuthentication":true,"storeArtifactsLocally":true}'
if [[ -n ${GHCR_TOKEN:-} ]]; then
  remote=$(jq -c '. + {username:env.GITHUB_ACTOR,password:env.GHCR_TOKEN}' <<< "$remote")
fi
create docker-ghcr "$remote"
create docker '{"rclass":"virtual","repositories":["docker-ghcr"]}'
for repo in docker-staging-local docker-release-local; do
  create "$repo" '{"rclass":"local"}'
done
