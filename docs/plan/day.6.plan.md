# Day 6: Argo CD, secrets and HTTPS

**Goal:** the app is on `https://eks-queue-platform.anglitj.com`, and Argo CD put it there from
Git. **AWS cost:** about US$0.49 an hour, from `make up` until `make down` finishes.

Steps 1 to 3 are free, so finish them before `make up`.

## The key ideas

- **Git is the source of truth.** Argo CD compares the cluster with the `main` branch and makes
  the cluster match. To deploy, you push. A manual change gets undone.
- **One Application installs the others.** Terraform installs Argo CD and one Application,
  `root`. Root installs everything in `gitops/`: two add-ons, then the app.
- **Order comes from sync waves.** Lower numbers go first, and each must be healthy before the
  next starts. In the app: secret, then migration, then pods.
- **Pods get AWS permissions without keys.** Pod Identity ties an IAM role to one service
  account. External Secrets can read the value of one secret, and nothing else.
- **The password never touches Git or Terraform.** External Secrets copies it from Secrets
  Manager into the cluster.
- **An Ingress becomes a load balancer.** The controller creates it, so Terraform doesn't know
  about it. `make down` must remove it first, or deleting the network fails.
- **Only you can open the site.** `POST /jobs` has no login, so the load balancer accepts your
  IP address only.

## Read in this order

1. `infra/cluster/argocd.tf`
2. `gitops/values.yaml`, then `gitops/templates/app.yaml`
3. `gitops/templates/aws-load-balancer-controller.yaml` and `external-secrets.yaml`
4. `charts/app/templates/database-secret.yaml`, `migrate.yaml` (the waves) and `ingress.yaml`
5. `scripts/remove-app.sh`
6. `infra/bootstrap/certificate.tf`

## 1. Create the certificate

Once only: it stays when the cluster is destroyed.

```bash
export AWS_PROFILE=jemora
cd infra/bootstrap
terraform plan -out=bootstrap.tfplan   # expect 1 to add, 1 to change (the CI plan role), 0 to destroy
terraform apply bootstrap.tfplan
terraform output certificate_validation_record
cd ../..
```

In Cloudflare, add that record: type **CNAME**, proxy status **DNS only**. Keep it, because
AWS checks it again at every renewal. Then wait, usually a few minutes:

```bash
aws acm list-certificates --region ap-southeast-1 \
  --query 'CertificateSummaryList[].[DomainName,Status]' --output text   # ISSUED
```

Then copy `infra/bootstrap/terraform.tfstate` somewhere private, replacing your Day 1 copy.
This file is Terraform's record of what bootstrap created. It exists only on your laptop, and
the old copy doesn't know about the certificate. Never commit it.

## 2. Check

```bash
make check
make chart     # 8 resources, then 3, all valid
make image     # Already in ECR
```

The tag that `make image` prints must match `app.image.tag` in `gitops/values.yaml`.

## 3. Commit and push

Before `make up`, because Argo CD reads GitHub, not your laptop.

```bash
git add .
git status   # no backend.hcl, .env or .tfstate files
git commit -m "Add Argo CD, External Secrets and HTTPS ingress"
git push
```

## 4. Create everything

```bash
time make up
make kubeconfig
kubectl -n argocd get applications -w   # until all four are Synced and Healthy, then Ctrl+C
```

You didn't deploy the app: Argo CD did. To watch it in the browser, run `make argocd` in a
second terminal.

## 5. Point the name at the load balancer

```bash
make status   # copy the ADDRESS that ends in elb.amazonaws.com
```

In Cloudflare, add a **CNAME** named `eks-queue-platform` with that address. Use **DNS only**:
through Cloudflare's proxy, requests would come from Cloudflare's addresses and be blocked.

The address is new for every cluster, so update this record each session.

## 6. Use it

```bash
URL=https://eks-queue-platform.anglitj.com
curl $URL/readyz
curl -sI http://eks-queue-platform.anglitj.com | head -3   # 301 to https
curl -s $URL/jobs -H 'content-type: application/json' -d '{"seconds":5}'; echo
curl -s $URL/jobs/<job id>   # done, after a few seconds
```

Then open the address on your phone with Wi-Fi off. It should time out.

## 7. Watch Argo CD work

Undo a manual change:

```bash
kubectl -n app scale deployment web --replicas 5
kubectl -n app get deployment web -w   # soon back to 2
```

Deploy through Git: set `web.replicas` to 3 in `charts/app/values.yaml`, commit and push. Argo
CD checks GitHub every few minutes, so wait, or press **Refresh** in the browser. Then revert it
with `git revert HEAD` and push again.

## 8. Destroy it

```bash
time make down
```

It deletes the app and its load balancer **before** it asks for "yes". If you then answer no,
`make up` brings the app back. The leftover check should say `Nothing left.`

Delete the `eks-queue-platform` CNAME in Cloudflare, but keep the validation one. Add both
times to `docs/cost.md`, then commit and push that.

## If something fails

| Message | Likely cause |
|---|---|
| `no matching ACM Certificate found` | The certificate isn't `ISSUED` yet. Check the record from step 1 |
| `root` shows `ComparisonError` | `gitops/` isn't pushed to `main` |
| `app` never appears | It waits for the add-ons. Run `kubectl -n argocd describe application external-secrets` |
| `app` stays `Progressing` | Run `kubectl -n app get externalsecret,job,pods,ingress` and look for the first that isn't ready |
| The Ingress has no address | Run `kubectl -n kube-system logs deploy/aws-load-balancer-controller` |
| `AccessDenied` in an add-on's logs | It started before its role was ready. Run `kubectl rollout restart` on it |
| `ImagePullBackOff` | The tag in `gitops/values.yaml` isn't in ECR |
| The site or `kubectl` times out | Your IP address changed. Run `make allow-ip`, then `make up` |
| `make down` stops at the app | Fix what it says and run it again. It is safe to repeat |

## Done when

- [ ] All four Applications are Synced and Healthy
- [ ] A job sent over HTTPS finished
- [ ] The site doesn't open from another network
- [ ] Argo CD undid a manual change and applied a pushed one
- [ ] `make down` finished and `make leftovers` says `Nothing left.`
- [ ] The code and both times are pushed

## Check yourself

The migration used to be a Helm `pre-install` hook. Argo CD runs those before everything else.
Why would the first install then have waited forever?

Next: [Day 7](day.7.plan.md), CI/CD.
