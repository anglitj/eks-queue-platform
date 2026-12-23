# "up" and "down" show the plan and wait for you to type "yes".
.DEFAULT_GOAL := help
.PHONY: help fmt check up down kubeconfig leftovers

# Always this profile, whatever the terminal has set.
export AWS_PROFILE := jemora
export AWS_REGION := ap-southeast-1

CLUSTER := terraform -chdir=infra/cluster

# Only your current public IP may reach the Kubernetes API.
SET_IP = ip="$$(curl -fsS -4 --max-time 10 https://checkip.amazonaws.com)" && export TF_VAR_admin_cidr="$$ip/32"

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

up: ## Create or update the cluster (COSTS MONEY until "make down")
	$(CLUSTER) init -input=false -backend-config=backend.hcl
	@$(SET_IP) && $(CLUSTER) apply

down: ## Destroy the cluster, then look for leftovers
	$(CLUSTER) init -input=false -backend-config=backend.hcl
	@$(SET_IP) && $(CLUSTER) destroy
	@scripts/check-leftovers.sh

kubeconfig: ## Point kubectl at the cluster
	aws eks update-kubeconfig --name eks-queue-platform --alias eks-queue-platform

leftovers: ## List anything from the cluster that still costs money
	@scripts/check-leftovers.sh
