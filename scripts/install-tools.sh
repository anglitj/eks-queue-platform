#!/usr/bin/env bash
# Installs pinned CLI tools for Linux x86_64 and verifies each published checksum.
# No root needed. Override the target with: BIN_DIR=/some/path scripts/install-tools.sh
set -euo pipefail

BIN_DIR="${BIN_DIR:-$HOME/.local/bin}"

KUBECTL_VERSION=v1.36.0 # kubectl supports clusters one minor version either side
HELM_VERSION=v4.3.3
ARGOCD_VERSION=v3.6.7
K9S_VERSION=v0.60.0
TFLINT_VERSION=v0.66.0
TRIVY_VERSION=v0.77.0
KUBECONFORM_VERSION=v0.8.0

[[ "$(uname -s)-$(uname -m)" == "Linux-x86_64" ]] || {
  echo "This script supports Linux x86_64 only." >&2
  exit 1
}

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$BIN_DIR"

# fetch <file URL> <checksum URL>: download a file and stop if its SHA-256 is wrong.
# Checksum files hold either one bare hash, or "<hash>  <filename>" lines.
fetch() {
  local file="$tmp/${1##*/}" sums="$tmp/sums" expected
  curl -fsSL --retry 3 -o "$file" "$1"
  curl -fsSL --retry 3 -o "$sums" "$2"
  expected="$(awk -v f="${1##*/}" 'NF==1 {print $1; exit} {n=$2; sub(/^[*]/,"",n); if (n==f) {print $1; exit}}' "$sums")"
  [[ -n "$expected" ]] || { echo "No checksum found for ${1##*/}" >&2; exit 1; }
  echo "$expected  $file" | sha256sum --check --quiet
}

put() { install -m 0755 "$1" "$BIN_DIR/$2" && echo "installed $2"; }

gh=https://github.com

u=https://dl.k8s.io/release/$KUBECTL_VERSION/bin/linux/amd64/kubectl
fetch "$u" "$u.sha256"
put "$tmp/kubectl" kubectl

u=https://get.helm.sh/helm-$HELM_VERSION-linux-amd64.tar.gz
fetch "$u" "$u.sha256sum"
tar -xzf "$tmp/${u##*/}" -C "$tmp"
put "$tmp/linux-amd64/helm" helm

u=$gh/argoproj/argo-cd/releases/download/$ARGOCD_VERSION
fetch "$u/argocd-linux-amd64" "$u/cli_checksums.txt"
put "$tmp/argocd-linux-amd64" argocd

u=$gh/derailed/k9s/releases/download/$K9S_VERSION
fetch "$u/k9s_Linux_amd64.tar.gz" "$u/checksums.sha256"
tar -xzf "$tmp/k9s_Linux_amd64.tar.gz" -C "$tmp" k9s
put "$tmp/k9s" k9s

u=$gh/terraform-linters/tflint/releases/download/$TFLINT_VERSION
fetch "$u/tflint_linux_amd64.zip" "$u/checksums.txt"
unzip -qo "$tmp/tflint_linux_amd64.zip" -d "$tmp"
put "$tmp/tflint" tflint

u=$gh/aquasecurity/trivy/releases/download/$TRIVY_VERSION
f=trivy_${TRIVY_VERSION#v}
fetch "$u/${f}_Linux-64bit.tar.gz" "$u/${f}_checksums.txt"
tar -xzf "$tmp/${f}_Linux-64bit.tar.gz" -C "$tmp" trivy
put "$tmp/trivy" trivy

u=$gh/yannh/kubeconform/releases/download/$KUBECONFORM_VERSION
fetch "$u/kubeconform-linux-amd64.tar.gz" "$u/CHECKSUMS"
tar -xzf "$tmp/kubeconform-linux-amd64.tar.gz" -C "$tmp" kubeconform
put "$tmp/kubeconform" kubeconform
