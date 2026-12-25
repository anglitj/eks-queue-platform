#!/usr/bin/env bash
# Builds, scans and pushes the app image. GitHub Actions runs this; "make image" does it by hand.
# With --no-push it stops after the scan, and doesn't need AWS.
set -euo pipefail
cd "$(dirname "$0")/.."

export AWS_REGION="${AWS_REGION:-ap-southeast-1}" AWS_PAGER=""
# GitHub Actions has temporary credentials instead of a named profile.
[[ -n "${CI:-}" ]] || export AWS_PROFILE="${AWS_PROFILE:-jemora}"
repository=eks-queue-platform/app
tag="$(scripts/image-tag.sh)"

if [[ "${1:-}" == "--no-push" ]]; then
  image="$repository:$tag"
else
  account="$(aws sts get-caller-identity --query Account --output text)"
  registry="$account.dkr.ecr.$AWS_REGION.amazonaws.com"
  image="$registry/$repository:$tag"

  # Tags are immutable, so an existing one can't be pushed again, and needn't be.
  tags="$(aws ecr describe-images --repository-name "$repository" --query 'imageDetails[].imageTags[]' --output text)"
  if grep -qw -- "$tag" <<<"$tags"; then
    echo "Already in ECR: $tag"
    exit 0
  fi
fi

# Without provenance, one push is one image. Otherwise the extra records would count
# towards the 10 images that the registry keeps.
docker build --platform linux/amd64 --provenance=false -t "$image" app
trivy image --severity CRITICAL --exit-code 1 "$image"

if [[ "${1:-}" == "--no-push" ]]; then
  echo "Built and scanned, not pushed: $tag"
  exit 0
fi

aws ecr get-login-password | docker login --username AWS --password-stdin "$registry"
docker push "$image"
echo "Pushed: $tag"
