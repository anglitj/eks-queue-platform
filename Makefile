# "up" and "down" show the plan and wait for you to type "yes".
.DEFAULT_GOAL := help
.PHONY: help fmt check lint chart up down allow-ip kubeconfig argocd status image leftovers

# Always this profile, whatever the terminal has set.
export AWS_PROFILE := jemora
export AWS_REGION := ap-southeast-1

CLUSTER := terraform -chdir=infra/cluster

# Only your current public IP may reach the Kubernetes API and the app.
SET_IP = ip="$$(curl -fsS -4 --max-time 10 https://checkip.amazonaws.com)" && export TF_VAR_admin_cidr="$$ip/32"

# The charts refuse to render without these, so checks use made-up ones.
CHART_TEST := --set image.repository=example.com/app,image.tag=test \
	--set database.host=db.example.com,database.awsSecretArn=test,database.region=test \
	--set ingress.hostname=example.com,ingress.certificateArn=test,ingress.allowedCidr=192.0.2.1/32
GITOPS_TEST := --set cluster.name=test,cluster.region=test,cluster.vpcId=test \
	--set cluster.imageRepository=example.com/app,cluster.databaseHost=db.example.com \
	--set cluster.databaseSecretArn=test,cluster.hostname=example.com \
	--set cluster.certificateArn=test,cluster.allowedCidr=192.0.2.1/32

# The second location has schemas for resources that Kubernetes itself doesn't know.
KUBECONFORM := kubeconform -strict -summary -kubernetes-version 1.36.0 -schema-location default \
	-schema-location 'https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json'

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

lint: ## Look for mistakes and security problems in Terraform and the charts
	tflint --chdir=infra/bootstrap
	tflint --chdir=infra/cluster
	trivy config --quiet --severity HIGH,CRITICAL --exit-code 1 --skip-dirs '**/examples' infra
	trivy config --quiet --severity HIGH,CRITICAL --exit-code 1 $(subst --set,--helm-set,$(CHART_TEST)) charts

chart: ## Check both Helm charts (no cluster needed)
	helm lint --strict charts/app $(CHART_TEST)
	helm template app charts/app $(CHART_TEST) | $(KUBECONFORM)
	helm lint --strict gitops $(GITOPS_TEST)
	helm template root gitops $(GITOPS_TEST) | $(KUBECONFORM)

up: ## Create or update the cluster (COSTS MONEY until "make down")
	$(CLUSTER) init -input=false -backend-config=backend.hcl
	@$(SET_IP) && $(CLUSTER) apply

down: ## Remove the app, destroy the cluster, then look for leftovers
	$(CLUSTER) init -input=false -backend-config=backend.hcl
	@scripts/remove-app.sh
	@$(SET_IP) && $(CLUSTER) destroy
	@scripts/check-leftovers.sh

allow-ip: ## Let your current IP in again, if it changed since "make up"
	@$(SET_IP) && aws eks update-cluster-config --name eks-queue-platform \
		--resources-vpc-config "publicAccessCidrs=$$TF_VAR_admin_cidr" --query update.status --output text
	aws eks wait cluster-active --name eks-queue-platform
	@echo 'The Kubernetes API is open to you again. Run "make up" to open the app too.'

kubeconfig: ## Point kubectl at the cluster
	aws eks update-kubeconfig --name eks-queue-platform --alias eks-queue-platform

argocd: ## Open Argo CD on https://localhost:8080 (user "admin")
	@printf 'Password: '
	@kubectl --context eks-queue-platform -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo
	kubectl --context eks-queue-platform -n argocd port-forward svc/argocd-server 8080:443

status: ## Show the Argo CD apps and the load balancer's address
	@kubectl --context eks-queue-platform -n argocd get applications
	@kubectl --context eks-queue-platform -n app get ingress

image: ## Build, scan and push the app image to ECR
	@scripts/push-image.sh

leftovers: ## List anything from the cluster that still costs money
	@scripts/check-leftovers.sh
