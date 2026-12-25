# eks-queue-platform

A small web API and a background worker that share a Postgres job queue, running on Amazon EKS.
Terraform builds the platform, Argo CD deploys from Git, and GitHub Actions releases every merge.

**The problem it solves:** CPU-heavy work inside a web server slows down every user. Here the API
only queues the work. Workers do it on separate nodes, so they can't starve the web pods.

## Architecture

```mermaid
flowchart LR
    user([Allowed IP]) -->|HTTPS| alb[Load balancer]

    subgraph vpc[VPC, two zones]
        alb --> web
        subgraph ondemand[On-demand nodes]
            web[Web pods]
            addons[Argo CD and add-ons]
        end
        subgraph spot[Spot node]
            worker[Worker pods]
        end
        web -->|add job| db[(RDS Postgres)]
        worker -->|claim job| db
    end

    sm[Secrets Manager] -->|database password| addons
```

| Layer | Owned by |
|---|---|
| AWS: VPC, EKS, RDS, ECR, IAM, and installing Argo CD | Terraform, applied by hand |
| Everything inside the cluster | Argo CD, from `gitops/` and `charts/` |
| The image tag | GitHub Actions |

## How a change is released

```mermaid
flowchart LR
    pr[Pull request] -->|tests, image scan| merge[Merge to main]
    merge --> ci[GitHub Actions]
    ci -->|push image| ecr[(ECR)]
    ci -->|commit new tag| git[gitops/values.yaml]
    git -->|read by| argo[Argo CD]
    argo -->|migrate, then update| cluster[Cluster]
    ecr -->|pull image| cluster
```

CI has no access to the cluster. Going back is a `git revert` of the tag commit, and nothing has
to be rebuilt.

## Worth a look

- **A queue in one SQL statement.** Workers claim jobs with `FOR UPDATE SKIP LOCKED`, so no two
  take the same one: [`app/src/queue.ts`](app/src/queue.ts)
- **Workers can stop at any time.** On SIGTERM a worker hands its job back. If it dies without
  warning, its heartbeat stops and another worker takes over: [`app/src/worker.ts`](app/src/worker.ts)
- **No stored cloud keys.** GitHub Actions signs in with OIDC and pods use Pod Identity:
  [`infra/bootstrap/github-oidc.tf`](infra/bootstrap/github-oidc.tf)
- **The password never enters Git or Terraform state.** AWS creates it and External Secrets copies
  it into the cluster: [`charts/app/templates/database-secret.yaml`](charts/app/templates/database-secret.yaml)
- **Ordered deployments.** Secret, then migration, then pods. A failed migration stops the
  release: [`charts/app/templates/migrate.yaml`](charts/app/templates/migrate.yaml)
- **A teardown that cleans up after Kubernetes.** The load balancer isn't in Terraform, so it is
  removed first: [`scripts/remove-app.sh`](scripts/remove-app.sh)

## Run it

The cluster costs about **US$0.49 an hour**, so it exists only while in use. Creating or destroying
it takes roughly 12 to 14 minutes. See [`docs/cost.md`](docs/cost.md).

```bash
make help     # all commands
make check    # validate Terraform
make chart    # validate the Helm charts
make up       # create everything: shows the plan and asks first
make status   # the Argo CD apps and the load balancer's address
make down     # destroy everything, then look for leftovers
```

It is set up for one AWS account and one domain. To run your own copy, change the AWS profile,
IAM user, hostname and GitHub subject in the `variables.tf` files, and the repository address in
`infra/cluster/argocd.tf` and `gitops/templates/app.yaml`. Then follow the
[day-by-day build guide](docs/plan/README.md), starting with Day 0.

The app alone needs only Docker. It then answers on `localhost:3000`:

```bash
cd app && docker compose --profile app up -d --build
```

## What production would need

This is a learning project that is destroyed after each session. These shortcuts are deliberate:

| Here | Production |
|---|---|
| One NAT gateway | One per zone |
| Single-zone database, no backups | Multi-AZ, backups, deletion protection |
| The app uses the database's main user | Its own user with fewer rights |
| No login, only one IP address allowed | Authentication, rate limits and a firewall (WAF) |
| A fixed number of pods and nodes | Autoscaling, with workers following the queue length |
| `/metrics` exists, but nothing collects it | Prometheus, dashboards and alerts |
| No network policies | Deny by default |
| One environment, one AWS account | Separate staging and production accounts |

## More

- [Design decisions](docs/decisions/): what was chosen, and what it costs
- [Build notes](docs/notes.md): problems and what they taught me
- [Build guide](docs/plan/README.md): the project day by day
