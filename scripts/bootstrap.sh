#!/usr/bin/env bash
# Однократно на новом томе JCR. Имена репозиториев берём из шаблонов этой версии.
set -euo pipefail
docker compose run -T --rm --no-deps --user 0:0 --entrypoint sh artifactory -ec '
  dir=/var/opt/jfrog/artifactory/etc/artifactory
  test ! -f "$dir/artifactory.repository.config.latest.json"
  mkdir -p "$dir"
  cat > "$dir/artifactory.config.import.yml"
  chown 1030:1030 /var/opt/jfrog/artifactory /var/opt/jfrog/artifactory/etc "$dir" "$dir/artifactory.config.import.yml"
' <<'YAML'
version: 1
GeneralConfiguration:
  baseUrl: "http://localhost:8081"
OnboardingConfiguration:
  repoTypes:
    - docker
YAML
