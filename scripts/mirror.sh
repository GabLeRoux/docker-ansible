#!/usr/bin/env bash
# Copy the version tags that MIRROR does not have yet from IMAGE, with the same digest, then move the moving tags.
# A run that failed is caught up by the next one.
# Environment: IMAGE, MIRROR, MOVE_LATEST and SIGN, as in publish.sh
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)

say() { echo "$*" | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"; }
copy() { skopeo copy --quiet --all --preserve-digests "docker://$1" "docker://$2"; }

tags=$(skopeo list-tags "docker://$IMAGE" | jq -r '.Tags[]')

for tag in $(grep -E '^[0-9]+\.[0-9]+\.[0-9]+(-[0-9]{8})?$' <<< "$tags"); do
  status=$("$here/tag-status.sh" "$MIRROR" "$tag")
  if [ "$status" = exists ]; then continue; fi
  digest=sha256:$(skopeo inspect --raw "docker://$IMAGE:$tag" | sha256sum | cut -d' ' -f1)
  copy "$IMAGE@$digest" "$MIRROR@$digest"
  if [ "${SIGN:-}" = true ]; then cosign sign --yes "$MIRROR@$digest"; fi
  copy "$IMAGE@$digest" "$MIRROR:$tag"
  say "Published $MIRROR:$tag, $digest."
done

moving=$(grep -E '^[0-9]+$' <<< "$tags")
if [ "${MOVE_LATEST:-}" = true ]; then moving+=" latest"; fi
for tag in $moving; do
  copy "$IMAGE:$tag" "$MIRROR:$tag"
  say "$MIRROR:$tag is up to date."
done
