# Image prompts

Prompts for generating one picture per day of the [build plan](../plan/README.md) with Gemini.

1. Paste the style prompt first.
2. Send the other prompts **one at a time in the same chat**, so the images match.

If a label is misspelled or an arrow is wrong, reply in the same chat with something specific,
such as `Keep everything the same, but correct the label "NAT gateway"`. If an image is too
crowded, ask for one section at a time.

## Style (paste first)

```text
I will ask you for a series of technical infographics about one project. Use this style for every image:
- Landscape 16:9, high resolution, flat vector style, white background, generous spacing
- Colours: blue = application, orange = AWS, purple = Kubernetes, green = success, red = failure or blocked, grey = developer laptop
- Simple icons, rounded boxes, clear arrows, large readable sans-serif text
- Use only the text I put in quotes, spelled exactly. Do not add other labels, numbers or logos.
- Title at the top, one-line takeaway at the bottom
Reply "ready" and wait for my first image request.
```

## Overview: the whole journey

```text
Create an image titled "EKS Queue Platform: Day 0 to Day 8".
Show a winding left-to-right road with 9 milestones, each with an icon:
"Day 0: Tools" (toolbox)
"Day 1: AWS foundation" (bucket and key)
"Day 2: API and queue" (database table)
"Day 3: Worker and container" (gear in a box)
"Day 4: VPC and EKS" (cluster of servers)
"Day 5: Database and Helm" (database and ship's wheel)
"Day 6: Argo CD and HTTPS" (sync arrows and padlock)
"Day 7: CI/CD" (pipeline)
"Day 8: Write-up and teardown" (document and broom)
Give Days 0-7 a green check mark. Highlight Day 8 with a "You are here" pin.
Put a green band under Days 0-3 labelled "No hourly AWS cost" and an orange band under Days 4-8 labelled "Hourly AWS cost".
Takeaway: "Build it locally for free, then run it on AWS."
```

## Day 0: tools and accounts

```text
Create an image titled "Day 0: Tools and Accounts".
Centre: a grey developer laptop with a toolbox containing 8 tools: "make", "kubectl", "helm", "argocd", "k9s", "tflint", "trivy", "kubeconform".
Left: a download arrow into the laptop, passing through a shield labelled "Checksum verified".
Upper right: an arrow from the laptop to an orange cloud labelled "AWS access checked".
Lower right: an arrow from the laptop to a code repository box labelled "GitHub Actions", with two padlocks labelled "Read-only by default" and "Actions pinned to a commit SHA".
Takeaway: "A working toolset and a safe starting point."
```

## Day 1: AWS foundation

```text
Create an image titled "Day 1: AWS Foundation" with two sections.

Left section, "Built once with Terraform": a laptop with an arrow labelled "terraform apply" to an orange AWS area containing 4 boxes:
"S3: Terraform state" (bucket)
"IAM: GitHub sign-in" (ID badge)
"ECR: container images" (stacked boxes)
"Budget alert" (bell)

Right section, "Sign-in without stored keys": a numbered flow between "GitHub Actions" and "AWS":
1. "Workflow sends a signed token"
2. "AWS checks repo and branch"
3. "AWS returns temporary credentials"
Below it, two paths: "Push to main" leads to "Deploy role", and "Pull request" leads to "Plan role".
Show a crossed-out key labelled "No stored secrets".

Takeaway: "These resources stay when the cluster is destroyed."
```

## Day 2: the API and the queue

```text
Create an image titled "Day 2: The Database Table Is the Queue" with three sections.

Top, main flow: "User" sends an arrow labelled "POST /jobs" to a blue box "Web API", which has an arrow labelled "Add job" to a database "Postgres" containing a table "jobs" with several rows.

Middle, job life cycle: "pending" to "running" to "done" (green). A loop arrow from "running" back to "pending" labelled "Retry". A red arrow from "running" to "failed" labelled "After 3 attempts".

Bottom, safe claiming: a list of 3 job rows. "Worker A" locks "Job 1" with a padlock. "Worker B" skips over it and locks "Job 2". Label this "SKIP LOCKED: no two workers take the same job". Draw both workers with dashed outlines, labelled "Workers arrive on Day 3".

Takeaway: "Many workers can share one queue safely."
```

## Day 3: the worker and container

```text
Create an image titled "Day 3: Worker, Clean Shutdown and Container" with three sections.

Left, "Worker loop": a circular diagram with 4 steps: "Recover stale jobs", "Claim a job", "Run it", "Save result". Put a heart icon beside it labelled "Heartbeat every 5 s".

Middle, "Two ways to stop", with two horizontal lanes:
Green lane: "SIGTERM: please stop", then "Worker hands job back", then "Job is free at once"
Red lane: "SIGKILL: forced stop", then "Heartbeat stops", then "Job recovered after 30 s"

Right, "One image, three uses": a single container box "Container image" with arrows to "Web", "Worker" and "Migrations".

Takeaway: "A worker can stop at any time and its job is not lost."
```

## Day 4: VPC and EKS

```text
Create an architecture diagram titled "Day 4: VPC and EKS".

Main area, nested boxes:
- An outer orange box "AWS Region: Singapore".
- Inside it, a purple box "EKS control plane (run by AWS)", outside the VPC box.
- Also inside the region, a large box "VPC" with a "Public subnets" strip on top and a "Private subnets" area below, both spanning two columns labelled "Zone A" and "Zone B".
- In the public strip, in one zone only: "NAT gateway".
- In the private area: two blue servers labelled "On-demand node", one in each zone, and one orange server labelled "Spot node: workers only" in either zone.

Arrows:
- "Your laptop" to the control plane, through two padlocks labelled "Allowed IP" and "Allowed user".
- Control plane to and from the nodes.
- Nodes to the NAT gateway to "Internet", outbound only. A red blocked arrow shows the internet cannot start a connection to the nodes.

Small inset, "Taint and label": a pod "No toleration" is blocked from the Spot node with a red cross. A pod "Toleration + node selector" enters with a green check.

Bottom strip, three steps: "make up", then "Explore", then "make down", with a coin icon labelled "About US$0.42 per hour".

Takeaway: "Create the cluster, learn from it, destroy it the same day."
```

## Day 5: the database and the Helm chart

```text
Create an image titled "Day 5: Database and Helm Chart" with three sections.

Top, "From code to cluster", a left-to-right flow:
1. A grey laptop labelled "Your laptop", with an arrow labelled "make image" to an orange box "ECR: container images".
2. From the same laptop, an arrow labelled "make deploy" to a purple ship's wheel labelled "Helm chart".
3. From the ship's wheel, an arrow to a purple gear "Migrate job", labelled "Runs first". From the gear, a green arrow labelled "Success" to two blue boxes, "Web" and "Worker". A red arrow labelled "Failure" leads from the gear to a box "Old version keeps running".

Middle, "Inside the private subnets":
- Two servers labelled "On-demand node", each holding one blue pod "Web".
- One orange server labelled "Spot node", holding two blue pods "Worker" that fill it completely. A third pod "Worker" with a dashed outline waits outside, labelled "Pending: no room".
- An orange database "RDS Postgres" with a shield labelled "Only from the nodes, port 5432".
- Arrows from the web and worker pods to the database, with a padlock labelled "Verified TLS".
- A red blocked arrow from "Internet" to the database.

Bottom, "Nobody types the password", a left-to-right flow: "AWS creates it", then "Secrets Manager" (safe), then "Kubernetes Secret" (key), then "App pods".

Small coin icon in a corner, labelled "About US$0.45 per hour".

Takeaway: "One command puts the app on the cluster, next to a private database."
```

## Day 6: Argo CD, secrets and HTTPS

```text
Create an image titled "Day 6: Argo CD, Secrets and HTTPS" with four sections.

Top left, "Git is the source of truth", a left-to-right flow:
1. A grey laptop labelled "Your laptop", with an arrow labelled "git push" to a code repository box "GitHub: main branch".
2. A purple box "Argo CD" with circular sync arrows, and an arrow labelled "Reads" from it to the repository.
3. An arrow labelled "Makes it match" from Argo CD to a purple box "Cluster". A small red arrow into the cluster labelled "Manual change" is turned back, with the label "Undone".

Top right, "One Application installs the others", a tree:
- An orange box "Terraform" with an arrow to a purple box "root".
- From "root", arrows to two purple boxes side by side, "Load balancer controller" and "External Secrets", with a badge "First".
- Below them, a blue box "app" with a badge "Then".

Middle, "Order inside the app", four steps from left to right, joined by green arrows: "Secret store" (safe), "Database secret" (key), "Migrate job" (gear), "Web and Worker" (two blue pods). A small orange box "AWS Secrets Manager" has an arrow to "Database secret", labelled "Copied by External Secrets".

Bottom, "The way in":
- "Your IP address" has a green arrow labelled "HTTPS" to an orange box "Load balancer" with a padlock labelled "Free certificate". From there, an arrow leads to two blue pods "Web".
- "Everyone else" has a red blocked arrow to the load balancer.

Small coin icon in a corner, labelled "About US$0.49 per hour".

Takeaway: "Push to Git, and the cluster follows."
```

## Day 7: CI/CD

```text
Create an image titled "Day 7: CI/CD" with three sections.

Top, "From merge to running", a left-to-right flow:
1. A grey laptop labelled "Pull request", with an arrow labelled "Merge" to a code repository box "GitHub: main branch".
2. An arrow to a box "GitHub Actions" containing four steps in a row: "Test", "Build", "Scan", "Push image".
3. An arrow from "Push image" to an orange box "ECR: container images".
4. An arrow labelled "Write new tag" from GitHub Actions back to the main branch.
5. A purple box "Argo CD" with an arrow labelled "Reads" to the main branch and an arrow labelled "Updates" to a purple box "Cluster".
A red blocked arrow between GitHub Actions and the cluster, labelled "No access".

Middle, "Two kinds of runs", two horizontal lanes:
- Blue lane "Pull request": "Test", "Scan image", "Show Terraform plan". It ends at a sign labelled "Nothing is pushed".
- Green lane "Push to main": "Test", "Push image", "Deploy". It ends at a green check mark.

Bottom, "Going back": "New version" (red), then "git revert" (curved arrow), then "Old version" (green).

Takeaway: "Merge the change. The pipeline does the rest."
```

## Day 8: the write-up

```text
Create an image titled "Day 8: The Finished Platform" with two sections.

Top, "Who owns what", three boxes side by side, each with an arrow down to a shared purple box "EKS cluster" on an orange base "AWS":
- "Terraform" (orange), with the label "Builds AWS"
- "Argo CD" (purple), with the label "Runs the cluster"
- "GitHub Actions" (blue), with the label "Builds the image". Its arrow goes to a code repository box "Git" and not to the cluster.

Bottom, "What stays after make down", two columns:
- Green column "Stays": "State files", "Images", "Certificate", "CI roles"
- Grey column with dashed outlines "Gone": "Cluster", "Database", "Load balancer", "Network"

Takeaway: "Everything can be rebuilt from Git."
```
