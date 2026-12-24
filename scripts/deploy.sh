#!/usr/bin/env bash
# Installs or updates the app by hand. Temporary: from Day 6, Argo CD installs the chart and
# External Secrets creates the Secret.
set -euo pipefail
cd "$(dirname "$0")/.."

export AWS_PROFILE="${AWS_PROFILE:-jemora}" AWS_REGION="${AWS_REGION:-ap-southeast-1}" AWS_PAGER=""
context=eks-queue-platform # always this cluster, whatever kubectl points at
namespace=app

tag="$(scripts/image-tag.sh)"
url="$(terraform -chdir=infra/bootstrap output -raw ecr_repository_url)"
host="$(terraform -chdir=infra/cluster output -raw database_host)"
secret_arn="$(terraform -chdir=infra/cluster output -raw database_secret_arn)"

k() { kubectl --context "$context" "$@"; }

k create namespace "$namespace" --dry-run=client -o yaml | k apply -f -

# The password goes through pipes only: never on a command line, on disk or on screen.
# @uri escapes characters such as / and #, which would otherwise break the URL.
aws secretsmanager get-secret-value --secret-id "$secret_arn" --query SecretString --output text |
  jq -j --arg host "$host" '"postgres://\(.username | @uri):\(.password | @uri)@\($host):5432/app"' |
  k -n "$namespace" create secret generic app-database \
    --from-file=DATABASE_URL=/dev/stdin --dry-run=client -o yaml |
  k apply --server-side -f -

helm upgrade --install app charts/app \
  --kube-context "$context" --namespace "$namespace" \
  --set image.repository="$url" --set image.tag="$tag" \
  --wait --timeout 5m

k -n "$namespace" get pods -o wide
