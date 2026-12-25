#!/usr/bin/env bash
# set-image-tag.sh <tag>: writes the tag into gitops/values.yaml, commits and pushes. This is
# the deployment: Argo CD sees the commit and updates the cluster. GitHub Actions runs it.
set -euo pipefail
cd "$(dirname "$0")/.."

tag="${1:?usage: set-image-tag.sh <tag>}"
file=gitops/values.yaml

# An older run that finishes late, or is started again, must not undo a newer release.
newest="$(scripts/image-tag.sh)"
if [[ "$tag" != "$newest" ]]; then
  echo "app/ has changed since $tag. The run for $newest will deploy it."
  exit 0
fi

sed -i -E "s/^( +tag: ).*/\1$tag/" "$file"
grep -q "^ *tag: $tag\$" "$file" || { echo "No tag line in $file" >&2; exit 1; }
if git diff --quiet -- "$file"; then
  echo "Already deployed: $tag"
  exit 0
fi

git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
git commit -m "Deploy app ${tag:0:7}" -- "$file"
# If someone pushed in the meantime, put this commit on top of theirs and try once more.
git push origin HEAD:main || { git pull --rebase origin main && git push origin HEAD:main; }
