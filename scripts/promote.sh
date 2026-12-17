#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=${1:?Usage: scripts/promote.sh VERSION}
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
registry=localhost:8081
source="$registry/docker/maestroevgeniyponasenkov/pipeline-lab:$version"
stage="$registry/docker-staging-local/pipeline-lab:$version"
docker pull --platform linux/amd64 "$source"
docker tag "$source" "$stage"
docker push "$stage"
docker run --platform linux/amd64 -d --name pipeline-lab-qa -p 127.0.0.1:18080:8000 "$stage"
trap 'docker rm -f pipeline-lab-qa >/dev/null' EXIT
scripts/smoke.sh http://localhost:18080 "$version"
jf rt docker-promote pipeline-lab docker-staging-local docker-release-local \
  --source-tag="$version" --target-tag="$version" --copy=true
jf rt s "docker-release-local/pipeline-lab/$version/*" --include="path" --fail-no-op
docker pull --platform linux/amd64 "$registry/docker-release-local/pipeline-lab:$version"
for image in "$source" "$stage" "$registry/docker-release-local/pipeline-lab:$version"; do
  id=$(docker image inspect --format '{{.Id}}' "$image")
  echo "$image $id"
  [[ "$id" == "$(docker image inspect --format '{{.Id}}' "$source")" ]]
done
