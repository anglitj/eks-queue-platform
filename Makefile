# Nothing in this Makefile applies or destroys infrastructure yet.
.DEFAULT_GOAL := help
.PHONY: help fmt check

help: ## List the available commands
	@awk -F ':.*## ' '/^[a-z-]+:.*## / {printf "%-10s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

fmt: ## Format all Terraform files
	terraform fmt -recursive infra

check: ## Check formatting and validate Terraform (no AWS changes)
	terraform fmt -recursive -check infra
	terraform -chdir=infra/bootstrap init -input=false
	terraform -chdir=infra/bootstrap validate
