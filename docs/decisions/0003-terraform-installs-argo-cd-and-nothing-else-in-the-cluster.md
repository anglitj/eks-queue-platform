# 3. Terraform installs Argo CD, and Argo CD installs the rest

**Status:** accepted, 2026-12-24

## Context

Terraform could install everything in the cluster. Then every app release would need Terraform,
and two tools might manage the same resources.

## Decision

Terraform installs Argo CD and one Application, `root`. Root installs the add-ons and the app from
`gitops/`. Terraform passes in only what is new for each cluster, such as the database address.

## Consequences

- A release is a Git commit. CI needs no access to the cluster, and manual changes are undone.
- Rolling back is a `git revert`.
- Order needs care: sync waves put the add-ons before the app, and the secret before the migration.
- The load balancer is created inside the cluster, so Terraform doesn't know it. `make down` has to
  remove it first.
- Terraform needs to reach the cluster to plan, so CI can't plan while a cluster is running.
