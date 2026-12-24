# Day 4: the VPC and EKS

**Goal:** create a real cluster with two kinds of nodes, then destroy it completely.
**AWS cost:** about US$0.42 an hour, from `make up` until `make down` finishes. See
[`docs/cost.md`](../cost.md).

Allow about two hours. Creating the cluster takes roughly 15–20 minutes and destroying it
10–15, so don't start if you can't stay to the end.

## The key ideas

- **AWS runs the control plane, you run the nodes.** EKS hosts the Kubernetes API and its
  database. The nodes are EC2 instances in your VPC.
- **Private nodes, one way out.** Nodes have no public address. They reach the internet
  through the NAT gateway, and nothing on the internet can start a connection to them.
- **Two locks on the API.** The network lock: only your IP address can connect. The identity
  lock: an *access entry* says which IAM user may do what.
- **A taint repels, a label attracts.** The taint keeps ordinary pods off the worker nodes.
  The label lets worker pods ask for those nodes. Worker pods will need both a toleration
  and a node selector (Day 5).
- **Spot fits the workers.** AWS can take a Spot node back with two minutes' notice. Your
  worker hands its job back on SIGTERM, so no work is lost. The web pods stay on-demand.
- **Order matters.** A node is not Ready until the network add-on (`vpc-cni`) runs, so that
  is installed before the nodes. CoreDNS runs as pods, so it comes after them.

## Read in this order

1. `infra/cluster/versions.tf`: where the state is stored
2. `infra/cluster/vpc.tf`
3. `infra/cluster/eks.tf` (the most important file)
4. `infra/cluster/variables.tf` and `outputs.tf`
5. `Makefile`: `up`, `down` and how your IP address is passed in
6. `scripts/check-leftovers.sh`

## 1. Connect to the remote state

Only needed once. Run it from the top folder of the repo:

```bash
export AWS_PROFILE=jemora
echo "bucket = \"$(terraform -chdir=infra/bootstrap output -raw state_bucket)\"" \
  > infra/cluster/backend.hcl
make check
make leftovers   # should say: Nothing left.
```

## 2. Create the cluster

```bash
time make up
```

Read the plan before you type `yes`. The first time, expect **57 to add, 0 to change, 0 to
destroy**. Billing starts now.

## 3. Look around

```bash
make kubeconfig
kubectl get nodes -L workload,eks.amazonaws.com/capacityType,topology.kubernetes.io/zone
kubectl get pods -A -o wide
```

Expect three `Ready` nodes: two `ON_DEMAND` and one `SPOT` with `workload=worker`. All pods
should be `Running`. The worker node has only the add-on pods that run on every node.

## 4. See the taint work

This pod asks for the worker node but does not tolerate its taint:

```bash
kubectl run no-pass --image=registry.k8s.io/pause:3.10 \
  --overrides='{"spec":{"nodeSelector":{"workload":"worker"}}}'
kubectl describe pod no-pass | tail -5   # Pending: untolerated taint
```

This one does both:

```bash
kubectl run pass --image=registry.k8s.io/pause:3.10 \
  --overrides='{"spec":{"nodeSelector":{"workload":"worker"},"tolerations":[{"key":"workload","value":"worker","effect":"NoSchedule"}]}}'
kubectl get pods -o wide                 # Running, on the Spot node
kubectl delete pod no-pass pass
```

## 5. See the access entry

```bash
aws eks list-access-entries --cluster-name eks-queue-platform --region ap-southeast-1
kubectl auth whoami
```

Besides your user, the list has the two node roles and possibly an AWS service role. EKS
adds those itself.

## 6. Destroy it

Do this today, even if something above did not work.

```bash
time make down
```

Read the plan, type `yes` and wait. The leftover check at the end should say `Nothing left.`
Put both times in `docs/cost.md`.

## If something fails

| Message | Likely cause |
|---|---|
| `make up` stops partway | Fix the cause and run `make up` again: it continues. Or run `make down`. Resources already created cost money either way |
| `kubectl` hangs or times out | Your IP address changed. Run `make up` again; only the allowed address should change |
| `You must be logged in to the server` | `kubectl` is using another AWS identity. Run `make kubeconfig` again |
| `Error acquiring the state lock` | Another run is active, or one was interrupted. Make sure none is running, then use `terraform -chdir=infra/cluster force-unlock <ID>` |
| `UnfulfillableCapacity` on `workers` | No Spot capacity right now. Try later or add another instance type |
| `DependencyViolation` during destroy | Something Terraform doesn't know about still uses the VPC. Run `make leftovers` |

## Commit

```bash
git add .
git status   # backend.hcl and .terraform/ must not be listed
git commit -m "Add VPC and EKS cluster"
git push
```

`infra/cluster/.terraform.lock.hcl` **should** be listed.

## Done when

- [ ] `kubectl get nodes` shows two on-demand nodes and one Spot node
- [ ] You have seen one pod refused by the taint and one accepted
- [ ] `make down` finished and `make leftovers` says `Nothing left.`
- [ ] Both times are in `docs/cost.md`
- [ ] The code is pushed

## Check yourself

If worker pods had the toleration but no node selector, where could they run, and why would
that be a problem?

Next: [Day 5](day.5.plan.md), the database and the Helm chart.
