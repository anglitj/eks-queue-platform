# Day 1: bootstrap

**Goal:** remote state, keyless GitHub sign-in, an image registry and a budget alert.
**AWS cost:** nothing hourly; expect cents a month for storage.

## The key ideas

- **State** is Terraform's record of the resources it owns. In S3 it survives losing your
  laptop, versioning can undo a bad write, and locking stops two runs writing at once.
- **Bootstrap is separate** because the state bucket cannot store its own state before it
  exists. It also holds what must survive destroying the cluster, such as the images.
- **OIDC replaces stored keys.** GitHub gives a workflow a signed token that says which repo
  and branch it runs for. AWS checks it and returns credentials that expire within the hour.
- **A role has two policies.** The *trust policy* says who may use it. The *permission
  policy* says what it can do.
- **The token's subject has a newer format.** Repos created after 15 July 2026 include
  numeric IDs, so trust policies from older tutorials will not match:

```
repo:anglitj@142798786/eks-queue-platform@1506361715:ref:refs/heads/main
```

## Read in this order

All in `infra/bootstrap/`:

1. `versions.tf`: version pins, the `jemora` profile and default tags
2. `variables.tf`: what can change, and the check that rejects wildcards in the subject
3. `state.tf`: the bucket and each of its protections
4. `github-oidc.tf`: looking up (`data`) versus managing (`resource`); trust versus permissions
5. `ecr.tf`: why image tags are immutable
6. `budget.tf`: an alert, not a spending cap
7. `outputs.tf`: values needed in step 3

Then read `.github/workflows/oidc-check.yml`.

## 1. Preview

```bash
export AWS_PROFILE=jemora
cd infra/bootstrap
cp terraform.tfvars.example terraform.tfvars   # then edit in your email address
terraform init
terraform plan -out=bootstrap.tfplan
```

The first time, expect **13 to add, 0 to change, 0 to destroy**. Stop if you see any change
or destroy. `-out` saves the plan, so `apply` does exactly what you reviewed.

## 2. Apply

```bash
terraform apply bootstrap.tfplan
```

Then back up `terraform.tfstate` somewhere private. It exists only on your machine. Back it
up again after any later change to bootstrap, and never commit it.

## 3. Give GitHub the role names

```bash
R=anglitj/eks-queue-platform
gh variable set CI_PLAN_ROLE_ARN -R $R --body "$(terraform output -json ci_role_arns | jq -r .plan)"
gh variable set CI_DEPLOY_ROLE_ARN -R $R --body "$(terraform output -json ci_role_arns | jq -r .deploy)"
```

These are variables, not secrets: a role ARN is useless without a valid token.

## 4. Commit and push

```bash
cd ../..
git init -b main
git add .
git status
```

Stop if the list shows `terraform.tfvars` or a `.tfstate` file. Otherwise:

```bash
git commit -m "Add bootstrap infrastructure and OIDC check"
git remote add origin https://github.com/anglitj/eks-queue-platform.git
git push -u origin main
gh run watch   # should show the ci-deploy role
```

## 5. Test the pull request role

```bash
git switch -c test-oidc
git commit --allow-empty -m "Test plan role"
git push -u origin test-oidc
gh pr create --fill
gh pr checks --watch   # then open the run: it should show ci-plan
```

Then close the pull request:

```bash
gh pr close test-oidc --delete-branch
git switch main
```

## If something fails

| Message | Likely cause |
|---|---|
| `Not authorized to perform sts:AssumeRoleWithWebIdentity` | Compare the run's "Show the token subject" line with the role's trust policy |
| `Could not load credentials from any providers` | The GitHub variable is missing or misspelled |
| `EntityAlreadyExists` | The resource already exists. Find out who owns it before changing anything |
| `AccessDenied` during apply | `terraform-user` lacks the permission named in the message |

## Result

Checked on 22 Dec 2026:

- [x] A push to `main` gets the deploy role
- [x] A pull request gets the plan role
- [x] GitHub has no stored secrets
- [x] The state bucket has versioning on, and image tags are immutable

## Check yourself

What could go wrong if the trust policy did not check the subject?

Next: [Day 2](day.2.plan.md)
