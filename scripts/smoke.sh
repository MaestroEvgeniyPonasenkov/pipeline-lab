#!/usr/bin/env bash
set -euo pipefail
url=${1:?Usage: smoke.sh BASE_URL EXPECTED_VERSION}
version=${2:?Missing version}
curl --fail-with-body --silent --show-error --retry 10 --retry-all-errors \
  --retry-delay 1 --max-time 4 --retry-max-time 25 "$url/health" |
  jq -e 'select(.status == "ok")'
curl -fsS --max-time 4 "$url/" |
  jq -e --arg expected "$version" 'select(.service == "demo-app" and .version == $expected)'
