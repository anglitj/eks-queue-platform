#!/usr/bin/env bash
# Builds, scans and pushes the app image. Temporary: GitHub Actions does this from Day 7.
set -euo pipefail
cd "$(dirname "$0")/.."

export AWS_PROFILE="${AWS_PROFILE:-jemora}" AWS_REGION="${AWS_REGION:-ap-southeast-1}" AWS_PAGER=""
tag="$(scripts/image-tag.sh)"
url="$(terraform -chdir=infra/bootstrap output -raw ecr_repository_url)"

# Tags are immutable, so an existing one can't be pushed again, and needn't be.
found="$(aws ecr list-images --repository-name "${url#*/}" --query "imageIds[?imageTag=='$tag'].imageTag" --output text)"
if [[ -n "$found" ]]; then
  echo "Already in ECR: $tag"
  exit 0
fi

# Without provenance, one push is one image. Otherwise the extra records would count
# towards the 10 images that the registry keeps.
docker build --platform linux/amd64 --provenance=false -t "$url:$tag" app
trivy image --severity CRITICAL --exit-code 1 "$url:$tag"

aws ecr get-login-password | docker login --username AWS --password-stdin "${url%%/*}"
docker push "$url:$tag"
echo "To deploy it, set app.image.tag in gitops/values.yaml to $tag, then commit and push."
