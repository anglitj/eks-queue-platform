# Build plan

One guide per day, added together with that day's code.

| Day | Topic | Hourly AWS cost? | Status |
|---|---|---|---|
| [0](day.0.plan.md) | Tools and accounts | No | Done |
| [1](day.1.plan.md) | State bucket, GitHub sign-in, image registry, budget | No | Done |
| [2](day.2.plan.md) | App: API, queue, migrations | No, local | Done |
| [3](day.3.plan.md) | App: worker, clean shutdown, container image | No, local | Done |
| [4](day.4.plan.md) | VPC and EKS | **Yes** | Done |
| [5](day.5.plan.md) | RDS and Helm chart | **Yes** | Done |
| [6](day.6.plan.md) | Argo CD, secrets, HTTPS on `eks-queue-platform.anglitj.com` | **Yes** | Done |
| [7](day.7.plan.md) | CI/CD | **Yes** | Done |
| [8](day.8.plan.md) | Write-up and teardown | Only for screenshots | Ready to review |

The app comes before the cluster, so it can be debugged locally for free.

## Fixed decisions

| Topic | Choice |
|---|---|
| AWS profile | `jemora`, always set explicitly, never the default profile |
| Region | `ap-southeast-1` |
| Kubernetes | 1.36 |
| Apply and destroy | Always run by hand, after reading the plan |
| Long-lived resources | In `infra/bootstrap`, so destroying the cluster cannot remove them |

Autoscaling on queue depth, monitoring, network policies and failure drills are not part
of this version.

## Rules

- Run `export AWS_PROFILE=jemora` in every new terminal.
- From Day 4 on, destroy the cluster at the end of every session.
- Never commit `terraform.tfvars`, state files, `.env` or kubeconfig files.
- Write each problem and its fix in [`docs/notes.md`](../notes.md).
