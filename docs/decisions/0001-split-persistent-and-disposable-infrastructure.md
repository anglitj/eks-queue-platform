# 1. Split persistent and disposable infrastructure

**Status:** accepted, 2026-12-22

## Context

The cluster costs money every hour, so it is destroyed after each session. Some
resources must survive that: Terraform state, CI roles and container images.

## Decision

Use separate Terraform configurations, each with its own state:

- `infra/bootstrap` is applied once and kept: state bucket, CI roles, ECR, budget.
- `infra/cluster` is created and destroyed each session: VPC, EKS, RDS.

## Consequences

- Destroying the cluster cannot delete the images that Git refers to.
- CI can push images while no cluster exists.
- Bootstrap keeps local state, because it creates the bucket the others use. That
  state file needs a manual backup.
- Small storage charges for ECR and S3 continue between sessions.
