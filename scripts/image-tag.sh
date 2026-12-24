#!/usr/bin/env bash
# Prints the image tag: the last commit that changed app/. Commits that only touch docs or
# Terraform keep the same tag, so they don't need a new image.
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ -n "$(git status --porcelain -- app)" ]]; then
  echo "app/ has uncommitted changes. Commit first: the tag must match the code." >&2
  exit 1
fi
git log -1 --format=%H -- app
