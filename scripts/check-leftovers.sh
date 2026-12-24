#!/usr/bin/env bash
# Lists resources in the region that cost money and may have outlived the cluster.
# Read-only. Exits with 1 if it finds any, 2 if a check fails.
#
# It lists every load balancer, volume and so on, not just tagged ones: resources that
# Kubernetes creates, such as the app's load balancer, don't carry Terraform's tags. In this shared account, check
# who owns something before deleting it.
set -euo pipefail

export AWS_PROFILE="${AWS_PROFILE:-jemora}" AWS_REGION="${AWS_REGION:-ap-southeast-1}" AWS_PAGER=""
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
pids=()

# look <label> <aws arguments...>: start a query in the background.
look() {
  local label="$1" file="$tmp/${#pids[@]}"
  shift
  echo "$label" >"$file.label"
  aws "$@" --output text >"$file.out" &
  pids+=($!)
}

look "EKS clusters" eks list-clusters --query 'clusters[]'
look "Instances" ec2 describe-instances \
  --filters Name=instance-state-name,Values=pending,running,stopping,stopped \
  --query 'Reservations[].Instances[].[InstanceId,InstanceType,State.Name]'
look "NAT gateways" ec2 describe-nat-gateways \
  --filter Name=state,Values=pending,available,deleting \
  --query 'NatGateways[].[NatGatewayId,State]'
look "Elastic IPs" ec2 describe-addresses --query 'Addresses[].[AllocationId,PublicIp]'
look "Load balancers" elbv2 describe-load-balancers --query 'LoadBalancers[].[LoadBalancerName,State.Code]'
look "Volumes" ec2 describe-volumes --query 'Volumes[].[VolumeId,Size,State]'
look "RDS databases" rds describe-db-instances --query 'DBInstances[].[DBInstanceIdentifier,DBInstanceStatus]'

found=0
for i in "${!pids[@]}"; do
  label="$(<"$tmp/$i.label")"
  # If AWS refuses, stop: "unknown" must not look like "none".
  wait "${pids[$i]}" || { echo "Could not check: $label" >&2; exit 2; }
  out="$(<"$tmp/$i.out")"
  if [[ -z "$out" || "$out" == "None" ]]; then
    printf '%-16s none\n' "$label"
  else
    printf '%-16s FOUND\n%s\n' "$label" "$out"
    found=1
  fi
done

if ((found)); then
  echo "Something is still there. Check who owns it." >&2
  exit 1
fi
echo "Nothing left."
