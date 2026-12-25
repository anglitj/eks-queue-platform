# Day 7: CI/CD

**Goal:** you merge a pull request, and a few minutes later the new version is running. Nobody
runs `make image`, edits a tag or touches `kubectl`. **AWS cost:** about US$0.49 an hour, from
`make up` until `make down` finishes.

Steps 1 to 3 are free, so finish them before `make up`.

## The key ideas

- **CI builds, Argo CD deploys.** GitHub Actions pushes an image and changes one line in
  `gitops/values.yaml`. It has no access to the cluster, so it can't break it directly.
- **A pull request proves, `main` releases.** A pull request runs the tests, scans the image and
  shows the Terraform plan. Only a merge to `main` pushes anything.
- **Each job gets only what it needs.** The job that signs in to AWS can't write to the
  repository, and the job that writes to the repository can't sign in to AWS.
- **CI uses your scripts.** The same scripts run on your laptop, so you can test them there.
- **Terraform is never applied by CI.** You still run `make up` and read the plan.
- **Going back is a Git commit too.** Revert the deploy commit and Argo CD restores the old image.

## Read in this order

1. `.github/workflows/app-ci.yml` (the most important file)
2. `scripts/push-image.sh`, then `scripts/set-image-tag.sh`
3. `.github/workflows/infra-ci.yml` and `scripts/ci-plan.sh`
4. `.trivyignore`: the security findings we accept, and why
5. `.github/dependabot.yml`

## 1. Update the plan role

The plan needs one more read permission, to look up the newest node image.

```bash
export AWS_PROFILE=jemora
cd infra/bootstrap
terraform plan -out=bootstrap.tfplan   # expect 0 to add, 1 to change, 0 to destroy
terraform apply bootstrap.tfplan
cd ../..
```

Then replace your private copy of `infra/bootstrap/terraform.tfstate`.

## 2. Open a pull request

From now on, changes go through a pull request instead of straight to `main`.

```bash
make lint     # new: tflint and Trivy
git switch -c day-7
git add .
git status    # no backend.hcl, .env or .tfstate files
git commit -m "Add CI/CD workflows"
git push -u origin day-7
gh pr create --fill
gh pr checks --watch   # test, scan, check and plan should pass; release and deploy are skipped
```

Open the **Infra CI** run and read the plan on its summary page: 71 to add, because no cluster
is running.

## 3. Merge it

```bash
gh pr merge --squash --delete-branch   # also switches you back to main
gh run watch                           # App CI
```

The app hasn't changed, so expect `Already in ECR` and `Already deployed`. That still proves that
the deploy role works.

## 4. Create the cluster

```bash
time make up
make kubeconfig
kubectl -n argocd get applications -w   # until all four are Synced and Healthy, then Ctrl+C
make status
```

In Cloudflare, point the `eks-queue-platform` CNAME at the new address (**DNS only**).

## 5. Release a change

```bash
git switch -c release-2
```

In `app/src/web.ts`, change the `/healthz` answer to `{ status: "ok", release: 2 }`. Then:

```bash
git commit -am "Show the release in healthz"
git push -u origin release-2
gh pr create --fill
gh pr checks --watch
```

In a second terminal, watch the site during the whole update:

```bash
while sleep 1; do curl -s -m 5 -w ' %{http_code}\n' https://eks-queue-platform.anglitj.com/healthz; done
```

Then merge, and don't touch anything else:

```bash
gh pr merge --squash --delete-branch
gh run watch
```

A commit named `Deploy app ...` appears on `main`. Argo CD checks GitHub every few minutes, or
press **Refresh** in `make argocd`. The answers should change to `release: 2`, with a `200` every
time.

## 6. Go back

```bash
git pull                    # get the commit that CI made
git log --oneline -3        # find "Deploy app ..."
git revert --no-edit <that commit>
git push
```

The old image is still in ECR, so nothing is rebuilt. This changes only what runs: `app/` still
has the new code, and the next change to it deploys again.

## 7. See CI stop a mistake

On a new branch, change `202` to `200` in `app/src/web.ts`, push it and open a pull request. The
`test` check should fail. Close it with `gh pr close <branch> --delete-branch`.

## 8. Destroy it

```bash
time make down
```

Delete the `eks-queue-platform` CNAME in Cloudflare, but keep the validation one. Add both times
to `docs/cost.md`.

## If something fails

| Message | Likely cause |
|---|---|
| `AccessDenied ... ssm:GetParameter` in `plan` | Step 1 hasn't been applied |
| `Not authorized to perform sts:AssumeRoleWithWebIdentity` | The role doesn't trust this kind of run: `plan` needs a pull request, `release` needs `main` |
| `plan` says the cluster is running | Expected: the cluster's API only answers your IP address |
| Trivy finds a `CRITICAL` problem | Update the base image in `app/Dockerfile` or the package it names |
| `make lint` finds a new problem | Fix it, or add it to `.trivyignore` with the reason |
| `git push` is rejected on your laptop | CI added a commit. Run `git pull --rebase` |
| CI is green but the old version still runs | Argo CD hasn't looked yet. Press **Refresh** |

## Done when

- [ ] A pull request shows passing checks and a Terraform plan
- [ ] One merge put a new version on the site, with no failed requests
- [ ] Reverting the deploy commit brought the old version back
- [ ] A broken change failed its pull request
- [ ] `make down` finished and `make leftovers` says `Nothing left.`

## Check yourself

`set-image-tag.sh` refuses a tag that isn't the newest. What could go wrong without that check, if
two merges happen close together?

Next: [Day 8](day.8.plan.md), the write-up and teardown.
