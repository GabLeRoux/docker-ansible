#!/usr/bin/env bash
# Print "exists" or "missing" for a tag. Any other answer from the registry is an error (exit 1),
# so a caller never mistakes an unreadable registry for a free tag.
# Usage: tag-status.sh <registry>/<repository> <tag>
# REGISTRY_USER and REGISTRY_PASSWORD are optional and only used for ghcr.io.
set -euo pipefail

registry=${1%%/*} repository=${1#*/} tag=$2
credentials=/dev/null scheme=https host=$registry token_url=

case $registry in
  docker.io)
    host="registry-1.docker.io"
    token_url="https://auth.docker.io/token?service=registry.docker.io&scope=repository:$repository:pull"
    ;;
  ghcr.io)
    token_url="https://ghcr.io/token?service=ghcr.io&scope=repository:$repository:pull"
    ;;
  localhost:*) scheme=http ;; # the registry used by the tests
  *) echo "Unknown registry: $registry" >&2; exit 1 ;;
esac

curl_config=$(mktemp)
trap 'rm -f "$curl_config"' EXIT
if [ "$registry" = ghcr.io ] && [ -n "${REGISTRY_PASSWORD:-}" ]; then
  printf 'user = "%s:%s"\n' "$REGISTRY_USER" "$REGISTRY_PASSWORD" > "$curl_config"
  credentials=$curl_config
fi

request=(curl --silent --show-error --max-time 30 --retry 3)
if [ -n "$token_url" ]; then
  token=$("${request[@]}" --fail --config "$credentials" "$token_url" | jq -er .token)
  printf 'header = "Authorization: Bearer %s"\n' "$token" > "$curl_config"
fi

code=$("${request[@]}" --head --output /dev/null --write-out '%{http_code}' --config "$curl_config" \
  --header 'Accept: application/vnd.oci.image.index.v1+json, application/vnd.docker.distribution.manifest.list.v2+json, application/vnd.docker.distribution.manifest.v2+json, application/vnd.oci.image.manifest.v1+json' \
  "$scheme://$host/v2/$repository/manifests/$tag")

case $code in
  200) echo exists ;;
  404) echo missing ;;
  *) echo "Cannot read $1:$tag, the registry answered $code" >&2; exit 1 ;;
esac
