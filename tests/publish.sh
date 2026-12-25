#!/usr/bin/env bash
# Rehearse a publication with the tested images, in a registry on localhost:5000. Nothing leaves the machine.
# Usage: publish.sh <directory with image-amd64 and image-arm64>
set -euo pipefail

artifacts=$(cd "$1" && pwd)
cd "$(dirname "$0")/.."
export IMAGE=localhost:5000/ghcr MIRROR=localhost:5000/dockerhub
today=$(date -u +%Y%m%d)

step() { printf '\n== %s\n' "$*"; }
fail() { echo "FAILED: $*" >&2; exit 1; }
status() { scripts/tag-status.sh "$@"; }
digest() { skopeo inspect --raw "docker://$1" | sha256sum; }
same() { [ "$(digest "$1")" = "$(digest "$2")" ] || fail "$1 and $2 differ"; }

step 'Tag check: existing, missing and unreachable'
[ "$(status docker.io/gableroux/ansible 4.10.0)" = exists ] || fail 'an old published tag must exist'
[ "$(status docker.io/gableroux/ansible 0.0.0)" = missing ] || fail 'an unknown tag must be missing'
if status localhost:1/ansible 1.0.0; then fail 'an unreachable registry must be an error'; fi

step 'An unreachable registry publishes nothing'
if MIRROR=localhost:1/ansible scripts/publish.sh 1.0.0 "$artifacts"; then fail 'must stop with an error'; fi
[ "$(status "$IMAGE" 1.0.0)" = missing ] || fail 'nothing may be published'

step 'First publication, then the copy to the second registry'
scripts/publish.sh 1.0.0 "$artifacts"
scripts/mirror.sh
same "$IMAGE:1.0.0" "$MIRROR:1.0.0"
same "$IMAGE:1" "$MIRROR:1"
[ "$(status "$MIRROR" latest)" = missing ] || fail 'latest must not move'
first=$(digest "$IMAGE:1.0.0")
published=$(skopeo inspect --raw "docker://$MIRROR:1.0.0")
jq . <<< "$published"
for arch in amd64 arm64; do
  # The tested manifests are the published ones: the image itself, and its SBOM and provenance.
  archive=$artifacts/image-$arch/image.tar
  tested=$(tar -xOf "$archive" index.json | jq -r '.manifests[0].digest')
  for manifest in $(tar -xOf "$archive" "blobs/${tested/://}" | jq -r '.manifests[].digest'); do
    grep -q "$manifest" <<< "$published" || fail "$manifest was tested but not published"
    skopeo inspect --raw "docker://$MIRROR@$manifest" \
      | jq -r '.layers[].annotations["in-toto.io/predicate-type"] // empty'
  done > "/tmp/attestations-$arch"
  grep spdx "/tmp/attestations-$arch" || fail "no SBOM for $arch"
  grep slsa "/tmp/attestations-$arch" || fail "no provenance for $arch"
done

step 'Same packages: nothing to publish'
scripts/publish.sh 1.0.0 "$artifacts"
[ "$(status "$IMAGE" "1.0.0-$today")" = missing ] || fail 'an identical rebuild must not be published'

step 'Other packages: a dated tag, and the version tag does not change'
changed=$(mktemp -d)
cp -R "$artifacts/." "$changed"
echo 'changed=1' >> "$changed/image-amd64/contents.txt"
scripts/publish.sh 1.0.0 "$changed"
scripts/mirror.sh
[ "$(digest "$IMAGE:1.0.0")" = "$first" ] || fail 'the version tag was overwritten'
[ "$(digest "$MIRROR:1.0.0")" = "$first" ] || fail 'the version tag was overwritten in the second registry'
same "$IMAGE:1" "$IMAGE:1.0.0-$today"
same "$MIRROR:1" "$MIRROR:1.0.0-$today"

step 'Another change on the same day: the dated tag does not change either'
echo 'changed=2' >> "$changed/image-amd64/contents.txt"
dated=$(digest "$IMAGE:1.0.0-$today")
scripts/publish.sh 1.0.0 "$changed"
[ "$(digest "$IMAGE:1.0.0-$today")" = "$dated" ] || fail 'the dated tag was overwritten'

step 'A version that Docker Hub already has, read from the real registry'
MIRROR=docker.io/gableroux/ansible scripts/publish.sh 4.10.0 "$artifacts"
[ "$(status "$IMAGE" 4.10.0)" = missing ] || fail '4.10.0 must not be published again'

step 'All publication tests passed'
