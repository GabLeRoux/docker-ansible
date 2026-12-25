#!/usr/bin/env bash
# Test a local image, as root and as another user.
# Usage: image.sh <image>
set -euo pipefail

image=$1
playbooks=$(cd "$(dirname "$0")" && pwd)

# The default command prints the usage of ansible, and ends with an error because no host is given.
usage=$(docker run --rm "$image" 2>&1 || true)
grep 'usage: ansible' <<< "$usage"
docker run --rm "$image" ansible --version
docker run --rm "$image" pip check
docker run --rm --volume "$playbooks:/tests:ro" "$image" ansible-playbook /tests/playbook.yml
docker run --rm --user nobody --env HOME=/tmp --env ANSIBLE_REMOTE_TMP=/tmp/.ansible \
  --volume "$playbooks:/tests:ro" "$image" ansible-playbook /tests/playbook.yml
