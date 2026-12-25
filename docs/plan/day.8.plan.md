# Day 8: the write-up and teardown

**Goal:** someone who has never seen this project understands it in five minutes, and nothing is
left running. **AWS cost:** none, unless you start the cluster once more for screenshots.

## 1. Read it as a stranger

Read `README.md` from top to bottom, then `docs/notes.md` and `docs/decisions/`. For every
sentence, ask: **could I explain this in an interview?** If not, look it up or take it out.

Add your own problems to `docs/notes.md`. What confused you is worth more than what went well.

## 2. Fill in the measurements

In `docs/cost.md`, replace each `?` and add a row for every session. Then compare with the real
bill, which lags about a day: **Billing > Cost Explorer**, grouped by service. Other projects
share this account, so filter on the region Singapore.

## 3. Screenshots (optional, about US$0.50)

Run `make up`, update the CNAME, and take:

- Argo CD with all four Applications Synced and Healthy
- `kubectl -n app get pods -o wide`, with web and workers on different nodes
- a job that finished over HTTPS

Crop out your IP address and AWS account ID. Save the images in `docs/images/`, link them in
`README.md`, then run `make down`.

## 4. Publish it

```bash
git switch -c day-8
git add .
git status   # no backend.hcl, .env or .tfstate files
git commit -m "Write the README, decisions and build notes"
git push -u origin day-8
gh pr create --fill
gh pr checks --watch   # may say "no checks": documents don't start CI
gh pr merge --squash --delete-branch
```

Close Dependabot's `@types/node` 26 pull request. Then open the repository in a private browser
window and check that both diagrams appear and the links work.

On the repository page, add a description and topics such as `eks`, `terraform`, `argocd` and
`gitops`.

## 5. Check that nothing is left

```bash
make leftovers   # Nothing left.
```

In Cloudflare, only the certificate's validation record should remain. Look at Cost Explorer once
more in two days: the daily cost should be close to zero.

Bootstrap stays, for a few cents a month. That way, one `make up` brings the project back.

## Removing it for good

Only if you will never run it again. **This deletes the Terraform state and all images.**

1. Run `make down`, and check that `make leftovers` says `Nothing left.`
2. AWS refuses to delete a bucket or registry that isn't empty, and Terraform protects the bucket.
   In `infra/bootstrap/state.tf`, set `prevent_destroy` to `false` and add `force_destroy = true`
   to the bucket. In `ecr.tf`, add `force_delete = true` to the repository.
3. In `infra/bootstrap`, run `terraform apply` first, so that those settings take effect, and then
   `terraform destroy`. Read the plan: everything in it should be named after this project.
4. Delete the validation record in Cloudflare and the two `CI_...` variables in GitHub.

This also deletes the budget alert, which watches the **whole account**. Create another one if
other projects still run there. GitHub's sign-in provider stays, because other projects use it.

## Done when

- [ ] You can draw the architecture from memory in two minutes
- [ ] You can tell the story of one problem: symptom, cause, fix, lesson
- [ ] The README is on GitHub, with working diagrams and links
- [ ] `docs/cost.md` has no `?` left
- [ ] `make leftovers` says `Nothing left.`

## Check yourself

A new teammate asks: "Why not let GitHub Actions run `kubectl apply`?" What do you answer?
