# eks-queue-platform

> Work in progress.

A small web API and a background worker that share a Postgres job queue, running
on Amazon EKS. The CPU-heavy work runs on separate nodes, so it cannot starve the
web tier.

| Layer | Owned by |
|---|---|
| AWS: VPC, EKS, RDS, ECR, IAM, and installing Argo CD | Terraform |
| Everything inside the cluster | Argo CD |
| The image tag | GitHub Actions |

## Status

- [ ] Bootstrap: remote state, GitHub OIDC roles, image registry, budget
- [ ] App: web API, worker, migrations
- [ ] Cluster: VPC, EKS, RDS
- [ ] GitOps: Argo CD, add-ons, HTTPS ingress
- [ ] CI/CD
