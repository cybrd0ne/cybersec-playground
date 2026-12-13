# Harness targets. Included by the repository Makefile:
#   -include tools/harness/harness.mk
.PHONY: check verify ci-local review install-hooks sync tools adr

check:         ## harness checks: budgets, decision records, adapters, hook configuration
	bash tools/harness/check.sh

verify:        ## verification by asset type: [ARGS='--only shell' | '--changed origin/main' | --strict]
	bash tools/harness/verify.sh $(ARGS)

ci-local:      ## harness checks + verification, then the pass stamp for this exact tree
	bash tools/harness/ci-local.sh $(ARGS)

review:        ## independent review of the committed change against its base: [ARGS='--base origin/main']
	bash tools/harness/review-local.sh $(ARGS)

sync:          ## regenerate every per-tool adapter from its source (skills, roles, rules by file type)
	bash tools/harness/sync.sh

tools:         ## which AI tools this repository is set up for: make tools | make tools TOOLS=claude (removes other tools' files)
	bash tools/harness/tools.sh $(if $(TOOLS),set $(TOOLS),show) $(ARGS)

install-hooks: ## once per clone: git hooks for the push and commit rules
	git config core.hooksPath .githooks
	-git remote set-head origin --auto >/dev/null 2>&1
	@echo "git hooks installed (core.hooksPath=.githooks)"

adr:           ## decision records: make adr ARGS='new "Title"' | 'close 7 --outcome ARCHITECTURE.md' | list
	bash tools/harness/adr.sh $(ARGS)
