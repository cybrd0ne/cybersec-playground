.DEFAULT_GOAL := help
-include tools/harness/harness.mk
.PHONY: ci fmt help
ci:            ## harness checks + verification by asset type (incl. terraform validate of the laid-out templates); stamps the tree
	bash tools/harness/ci-local.sh $(ARGS)
fmt:           ## rewrite Terraform files to canonical format
	terraform fmt templates/aws
help:          ## list the targets
	@grep -hE '^[a-z-]+: *##' $(MAKEFILE_LIST) | sed 's/: *## */\t/' | expand -t 16
