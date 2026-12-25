# 4. Give pods AWS access with Pod Identity

**Status:** accepted, 2026-12-24

## Context

Two add-ons call AWS: the load balancer controller and External Secrets. Stored keys can leak, and
permissions on the node's role would be shared by every pod on it.

## Decision

Use EKS Pod Identity: one IAM role for one service account. The alternative was IRSA, the older way,
which needs an OIDC provider for each cluster.

## Consequences

- No stored keys, and no trust policy to change when a new cluster is created.
- External Secrets can read the value of one secret only.
- The app's own pods have no AWS access, because they don't need any.
- It needs an agent on every node, and works only on EKS.
