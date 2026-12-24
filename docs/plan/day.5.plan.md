# Day 5: the database and the Helm chart

**Goal:** the app runs on the cluster, with a private Postgres database, and you put it there
with one command. **AWS cost:** about US$0.45 an hour, from `make up` until `make down`
finishes.

Allow about two hours. Steps 1 and 2 are free, so finish them before `make up`.

## The key ideas

- **A chart is a set of templates.** Helm fills in the values, such as the image tag, and
  sends the resulting YAML to Kubernetes. Each `helm upgrade` is a new numbered release.
- **Migrations run first.** The `migrate` Job is a Helm *hook*: it must succeed before any
  new pod starts. If it fails, the old version keeps running.
- **Requests decide where a pod fits; limits cap what it uses.** The scheduler adds up the
  requests, not the real usage. Two workers fill a worker node.
- **An update needs room.** Kubernetes normally starts a new pod before stopping an old one.
  A full worker node has no room for that, so workers stop one first.
- **The database trusts a security group, not an address.** Only something that carries the
  nodes' security group can connect, on port 5432 only.
- **Nobody types the password.** AWS creates it and stores it in Secrets Manager.
  `make deploy` copies it into a Kubernetes Secret through pipes.
- **TLS with proof.** The image contains Amazon's public RDS certificates, so the app checks
  that it reached the real database.

## Read in this order

1. `infra/cluster/rds.tf`
2. `charts/app/values.yaml`
3. `charts/app/templates/worker.yaml` (the most important file)
4. `charts/app/templates/web.yaml` and `migrate.yaml`
5. `charts/app/templates/_helpers.tpl`: the parts all three share
6. `scripts/image-tag.sh`, `push-image.sh` and `deploy.sh`

## 1. Check the chart

```bash
make check
make chart                                      # 5 resources, all valid
helm template app charts/app \
  --set image.repository=x --set image.tag=y    # the YAML Kubernetes will get
```

## 2. Commit, then push the image

The commit comes first this time, because the image tag is the commit that last changed
`app/`. The script refuses to run if `app/` has uncommitted changes.

```bash
git add .
git status   # no backend.hcl, .env or .tfstate files
git commit -m "Add RDS database and Helm chart"
git push
make image
```

## 3. Create the cluster and the database

```bash
time make up       # expect 61 to add, 0 to change, 0 to destroy
make kubeconfig
```

The database is created at the same time as the cluster. Its address is private:

```bash
dig +short "$(AWS_PROFILE=jemora terraform -chdir=infra/cluster output -raw database_host)"   # 10.0.x.x
```

## 4. Deploy

```bash
make deploy
kubectl config set-context eks-queue-platform --namespace app
kubectl logs job/migrate     # applied: 001_jobs.sql
kubectl get pods -o wide
```

The two `web` pods should be on the on-demand nodes and both `worker` pods on the Spot node.

## 5. Run some jobs

In a second terminal, and leave it open:

```bash
kubectl port-forward svc/web 3000:80
```

In the first one:

```bash
curl localhost:3000/readyz   # ready: the app reached the database over TLS
for i in $(seq 20); do
  curl -s localhost:3000/jobs -H 'content-type: application/json' -d '{"seconds":5}'; echo
done
curl -s localhost:3000/metrics | grep '^jobs_pending'   # repeat: falls to 0 in about a minute
kubectl logs -l app.kubernetes.io/component=worker --prefix --tail 5
```

## 6. Stop a busy worker

```bash
curl -s localhost:3000/jobs -H 'content-type: application/json' -d '{"seconds":20}'; echo
kubectl logs -f -l app.kubernetes.io/component=worker --prefix --tail 2   # see who took it, then Ctrl+C
kubectl delete pod <that worker>      # within 20 seconds
curl -s localhost:3000/jobs/<job id>  # soon running again, attempts is 1, not 2
```

It is the same test as Day 3, but now Kubernetes sends the SIGTERM and starts a replacement.

## 7. Fill the worker node

```bash
kubectl scale deployment worker --replicas 3
kubectl get pods              # one worker stays Pending
kubectl get events --field-selector reason=FailedScheduling   # Insufficient cpu
kubectl scale deployment worker --replicas 2
```

Nothing adds a node by itself: node autoscaling isn't part of this version.

## 8. Destroy it

```bash
time make down
```

This deletes the database and its data too. The leftover check should say `Nothing left.`
Add both times to `docs/cost.md`, then commit and push that.

## If something fails

| Message | Likely cause |
|---|---|
| `Unable to locate credentials` or a wrong account | Run `export AWS_PROFILE=jemora` |
| `Output "database_host" not found` | The cluster isn't up, or `make up` stopped partway. Run it again |
| `make deploy` stops at `pre-install` or `pre-upgrade` | The migration failed. Run `kubectl -n app logs job/migrate` |
| `ImagePullBackOff` | The image isn't in ECR. Run `make image` |
| `CreateContainerConfigError` | The `app-database` Secret is missing. Run `make deploy` again |
| Connection timeouts in the logs | Network: the security group in `rds.tf` |
| `self-signed certificate in certificate chain` | The app didn't get the RDS certificates: check `DATABASE_CA_FILE` |
| Worker pods stay `Pending` | No Spot node yet, or it is full. Run `kubectl describe pod <name>` |

## Done when

- [ ] The image is in ECR
- [ ] Web pods are on on-demand nodes and workers on the Spot node
- [ ] 20 jobs finished
- [ ] A deleted worker handed its job back
- [ ] `make down` finished and `make leftovers` says `Nothing left.`
- [ ] The code and both times are pushed

## Check yourself

The `migrate` Job runs before the old pods stop. What does that mean for a migration that
renames a column?

From Day 6, Argo CD replaces `make deploy`, so that command and its script are gone.

Next: [Day 6](day.6.plan.md), Argo CD, secrets and HTTPS.
