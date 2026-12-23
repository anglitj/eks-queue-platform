# Day 0: tools and accounts

**Goal:** a working toolset and a safe starting point. **AWS cost:** none.

## 1. Install the tools

Read `scripts/install-tools.sh`, then run these from the repo folder:

```bash
sudo dnf install make unzip
scripts/install-tools.sh
```

The script downloads pinned versions into `~/.local/bin` and checks each file against its
published SHA-256 checksum.

| Tool | Used for |
|---|---|
| `make` | Short names for longer commands, defined in the `Makefile` |
| `kubectl` | Talking to the Kubernetes API |
| `helm` | Turning chart templates into Kubernetes YAML |
| `argocd` | Inspecting and syncing GitOps apps |
| `k9s` | Browsing a cluster in the terminal |
| `tflint` | Checking Terraform code |
| `trivy` | Scanning images and configuration |
| `kubeconform` | Validating Kubernetes YAML |

## 2. Check AWS

```bash
export AWS_PROFILE=jemora
aws sts get-caller-identity   # should end in user/terraform-user
aws configure get region      # ap-southeast-1
```

## 3. Set up GitHub Actions

In the GitHub repo, go to **Settings > Actions > General**:

1. Set **Workflow permissions** to read-only. Each workflow asks for any extra access.
2. Require actions to be pinned to a full-length commit SHA. A tag such as `v6` can be
   moved to different code; a commit SHA cannot.

## Done when

- [ ] Each tool prints its version
- [ ] `aws sts get-caller-identity` shows `terraform-user`
- [ ] The GitHub Actions settings are saved

Next: [Day 1](day.1.plan.md)
