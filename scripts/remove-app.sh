#!/usr/bin/env bash
# Deletes the app and waits until its load balancer is gone. "make down" runs this first.
#
# The controller in the cluster created the load balancer, so Terraform doesn't know about it.
# Left behind, it would block deleting the network, and nothing would be left to remove it.
set -euo pipefail

export AWS_PROFILE="${AWS_PROFILE:-jemora}" AWS_REGION="${AWS_REGION:-ap-southeast-1}" AWS_PAGER=""
cluster=eks-queue-platform

# list-clusters, because "not in the list" is a clear answer and an error still stops us.
clusters="$(aws eks list-clusters --query 'clusters[]' --output text)"
if ! grep -qw -- "$cluster" <<<"$clusters"; then
  echo "No cluster, so no app to remove."
  exit 0
fi

# A temporary kubeconfig, so this always talks to the right cluster.
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export KUBECONFIG="$tmp/config"
aws eks update-kubeconfig --name "$cluster" >/dev/null

if ! kubectl --request-timeout=15s get namespaces >/dev/null; then
  echo 'Cannot reach the cluster. If your IP address changed, run "make allow-ip" and try again.' >&2
  exit 1
fi

if [[ -n "$(kubectl get crd applications.argoproj.io --ignore-not-found -o name)" ]]; then
  # Root first, or it would put the app straight back. This leaves the add-ons running: the
  # controller is needed to delete the load balancer. "make up" installs root again.
  helm uninstall root --namespace argocd --ignore-not-found --wait
  echo "Deleting the app and its load balancer. This takes a few minutes."
  kubectl -n argocd delete application app --ignore-not-found --timeout=10m
fi

# Check with AWS too: any load balancer in this network, and the controller's security groups.
vpc="$(aws eks describe-cluster --name "$cluster" --query cluster.resourcesVpcConfig.vpcId --output text)"
for _ in {1..30}; do
  balancers="$(aws elbv2 describe-load-balancers \
    --query "LoadBalancers[?VpcId=='$vpc'].LoadBalancerName" --output text)"
  groups="$(aws ec2 describe-security-groups \
    --filters "Name=vpc-id,Values=$vpc" "Name=tag:elbv2.k8s.aws/cluster,Values=$cluster" \
    --query 'SecurityGroups[].GroupId' --output text)"
  if [[ -z "$balancers$groups" ]]; then
    echo "The app and its load balancer are gone."
    exit 0
  fi
  sleep 10
done
echo "Still there after 5 minutes: $balancers $groups" >&2
exit 1
