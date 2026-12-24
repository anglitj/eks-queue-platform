# "up" and "down" show the plan and wait for you to type "yes".
.DEFAULT_GOAL := help
.PHONY: help fmt check chart up down kubeconfig image deploy leftovers

# Always this profile, whatever the terminal has set.
export AWS_PROFILE := jemora
export AWS_REGION := ap-southeast-1

CLUSTER := terraform -chdir=infra/cluster

# Only your current public IP may reach the Kubernetes API.
SET_IP = ip="$$(curl -fsS -4 --max-time 10 https://checkip.amazonaws.com)" && export TF_VAR_admin_cidr="$$ip/32"

# The chart refuses to render without an image, so checks use a made-up one.
CHART_TEST := --set image.repository=example.com/app --set image.tag=test

help: ## List the available commands
	@awk -F ':.*## ' '/^[a-z-]+:.*## / {printf "%-10s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

fmt: ## Format all Terraform files
	terraform fmt -recursive infra

check: ## Check formatting and validate Terraform (no AWS changes)
	terraform fmt -recursive -check infra
	terraform -chdir=infra/bootstrap init -input=false
	terraform -chdir=infra/bootstrap validate
	$(CLUSTER) init -input=false -backend-config=backend.hcl
	$(CLUSTER) validate

chart: ## Check the Helm chart (no cluster needed)
	helm lint --strict charts/app $(CHART_TEST)
	helm template app charts/app $(CHART_TEST) | kubeconform -strict -summary -kubernetes-version 1.36.0

up: ## Create or update the cluster (COSTS MONEY until "make down")
	$(CLUSTER) init -input=false -backend-config=backend.hcl
	@$(SET_IP) && $(CLUSTER) apply

down: ## Destroy the cluster, then look for leftovers
	$(CLUSTER) init -input=false -backend-config=backend.hcl
	@$(SET_IP) && $(CLUSTER) destroy
	@scripts/check-leftovers.sh

kubeconfig: ## Point kubectl at the cluster
	aws eks update-kubeconfig --name eks-queue-platform --alias eks-queue-platform

image: ## Build, scan and push the app image to ECR
	@scripts/push-image.sh

deploy: ## Install or update the app on the cluster
	@scripts/deploy.sh

leftovers: ## List anything from the cluster that still costs money
	@scripts/check-leftovers.sh
