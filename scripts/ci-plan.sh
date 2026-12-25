#!/usr/bin/env bash
# Plans infra/cluster in GitHub Actions and puts the result on the run's summary page.
# On your own machine, use "make up": it shows the plan before asking.
set -euo pipefail
cd "$(dirname "$0")/.."

summary="${GITHUB_STEP_SUMMARY:-/dev/stdout}"
export AWS_PAGER="" TF_INPUT=0
export TF_VAR_aws_profile=""             # use the temporary credentials, not a named profile
export TF_VAR_admin_cidr="192.0.2.1/32" # a made-up address: nothing is applied

# Planning a running cluster means asking its API, and that only answers your IP address.
clusters="$(aws eks list-clusters --query 'clusters[]' --output text)"
if grep -qw eks-queue-platform <<<"$clusters"; then
  echo "**No plan:** the cluster is running, and CI can't reach it. Run \`make up\` to see the plan." >>"$summary"
  exit 0
fi

account="$(aws sts get-caller-identity --query Account --output text)"
terraform -chdir=infra/cluster init -backend-config="bucket=eks-queue-platform-tfstate-$account"

out="$(mktemp)"
trap 'rm -f "$out"' EXIT
# No lock: this role can only read the state bucket, so it can't create a lock file.
status=0
terraform -chdir=infra/cluster plan -lock=false -no-color >"$out" 2>&1 || status=$?

# The repository is public, so leave out the account ID.
sed -i "s/$account/ACCOUNT_ID/g" "$out"
cat "$out"
{
  grep -E '^(Plan:|No changes|Error:)' "$out" || true
  printf '\n<details><summary>Full plan</summary>\n\n```\n'
  cat "$out"
  printf '```\n\n</details>\n'
} >>"$summary"
exit "$status"
