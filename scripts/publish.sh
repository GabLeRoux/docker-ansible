#!/usr/bin/env bash
# Publish the tested images as one multi-architecture image. A version tag is written once.
# Usage: publish.sh <ansible version> <directory with image-amd64 and image-arm64>
# Environment:
#   IMAGE        where to publish
#   MIRROR       second registry, only read here: a tag that exists there is taken too
#   MOVE_LATEST  "true" to move the latest tag as well
#   SIGN         "true" to sign with the identity of the workflow
set -euo pipefail

version=$1
artifacts=$2
major=${version%%.*}
annotation=io.github.gableroux.docker-ansible.contents
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

say() { echo "$*" | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"; }

# Exits the script when a registry cannot be read: in doubt, nothing is published.
taken() {
  local image status found=1
  for image in "$IMAGE" "$MIRROR"; do
    status=$("$here/tag-status.sh" "$image" "$1") || { say "Cannot read $image, nothing is published."; exit 1; }
    [ "$status" = missing ] || found=0
  done
  return $found
}

copy() { skopeo copy --quiet --all --preserve-digests "$1" "docker://$2"; }

contents=$(cat "$artifacts/image-amd64/contents.txt" "$artifacts/image-arm64/contents.txt" | sha256sum | cut -d' ' -f1)

tag=$version
if taken "$version"; then
  published='' current=''
  status=$("$here/tag-status.sh" "$IMAGE" "$major")
  if [ "$status" = exists ]; then
    skopeo inspect --raw "docker://$IMAGE:$major" > "$work/current.json"
    published=$(jq -r --arg name "$annotation" '.annotations[$name] // ""' "$work/current.json")
    current=sha256:$(sha256sum "$work/current.json" | cut -d' ' -f1)
  fi
  if [ "$published" = "$contents" ]; then
    say "Tag $version already exists and its packages have not changed: nothing to publish."
    if [ "${MOVE_LATEST:-}" = true ]; then
      copy "docker://$IMAGE@$current" "$IMAGE:latest"
      say "Moved $IMAGE:latest to $current."
    fi
    exit 0
  fi
  tag=$version-$(date -u +%Y%m%d)
  say "Tag $version already exists and stays as it is: this rebuild gets the tag $tag."
  if taken "$tag"; then
    say "Tag $tag already exists: nothing to publish."
    exit 0
  fi
fi

# Join both images, with their SBOM and provenance, under one index. The tested manifests are not modified.
mkdir "$work/layout"
for arch in amd64 arm64; do
  tar -xf "$artifacts/image-$arch/image.tar" -C "$work/layout"
  image_index=$(jq -r '.manifests[0].digest' "$work/layout/index.json")
  cp "$work/layout/blobs/${image_index/://}" "$work/$arch.json"
done
jq -cs --arg name "$annotation" --arg contents "$contents" '{
  schemaVersion: 2,
  mediaType: "application/vnd.oci.image.index.v1+json",
  manifests: map(.manifests) | add,
  annotations: {
    ($name): $contents,
    "org.opencontainers.image.source": "https://github.com/GabLeRoux/docker-ansible",
    "org.opencontainers.image.description": "Ansible with the OpenSSH client and rsync, for CI jobs",
    "org.opencontainers.image.licenses": "MIT"
  }
}' "$work/amd64.json" "$work/arm64.json" > "$work/index.json"
digest=sha256:$(sha256sum "$work/index.json" | cut -d' ' -f1)
size=$(wc -c < "$work/index.json")
cp "$work/index.json" "$work/layout/blobs/${digest/://}"
jq -n --arg digest "$digest" --argjson size "$size" '{
  schemaVersion: 2,
  manifests: [{mediaType: "application/vnd.oci.image.index.v1+json", digest: $digest, size: $size}]
}' > "$work/layout/index.json"

# Tags come last, so that a tag never points to an incomplete or unsigned image.
copy "oci:$work/layout" "$IMAGE@$digest"
if [ "${SIGN:-}" = true ]; then cosign sign --yes "$IMAGE@$digest"; fi
if taken "$tag"; then
  say "Tag $tag appeared in the meantime: nothing to publish."
  exit 0
fi
copy "docker://$IMAGE@$digest" "$IMAGE:$tag"
copy "docker://$IMAGE@$digest" "$IMAGE:$major"
if [ "${MOVE_LATEST:-}" = true ]; then copy "docker://$IMAGE@$digest" "$IMAGE:latest"; fi
say "Published $IMAGE:$tag and moved $IMAGE:$major to $digest."
