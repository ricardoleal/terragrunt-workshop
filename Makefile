SHELL := /bin/bash

# `make bootstrap` installs the tools here. Put that directory first so every
# target works even in a shell that has not re-read its rc file since the
# install (a new PATH only reaches new terminals).
export PATH := $(HOME)/.local/bin:$(PATH)
export FLOCI_USER := $(shell id -u):$(shell id -g)
FLOCI_COMPOSE := docker compose --project-name terragrunt-workshop-floci -f floci.compose.yml

.PHONY: help bootstrap check fmt fmt-check validate tutorial-check \
	versions-check editor flush flush-docker \
	floci-start floci-status floci-logs floci-stop

help:
	@echo ""
	@echo "  make bootstrap        install tenv, the pinned terraform/terragrunt"
	@echo "                        and git-delta, and quiet Terragrunt logs"
	@echo "  make check            verify tenv, terraform and terragrunt"
	@echo "  make editor           add HCL support to the Cloud Shell editor"
	@echo "  make fmt              format every terragrunt.hcl file"
	@echo "  make fmt-check        fail if anything is unformatted (used by CI)"
	@echo "  make validate         validate all workshop units"
	@echo "  make versions-check   fail if .terraform-version/.terragrunt-version"
	@echo "                        drift from mise.toml"
	@echo "  make tutorial-check   validate the Cloud Shell sidebar snippets"
	@echo "  make flush            free disk space: remove every .terragrunt-cache/"
	@echo "                        and .terraform/ directory (state files stay)"
	@echo "  make flush-docker     flush, then also stop Floci and remove its"
	@echo "                        Docker images (emulator data stays)"
	@echo "  make floci-start      start Floci and dashboard; wait for readiness"
	@echo "  make floci-status     show Floci container status"
	@echo "  make floci-logs       show Floci logs"
	@echo "  make floci-stop       stop Floci (data stays in your home directory)"
	@echo ""

bootstrap:
	@bash scripts/bootstrap.sh

check:
	@bash scripts/check.sh

# HCL syntax in the Cloud Shell editor. make bootstrap calls this too;
# separate target so it can be re-run after a VM restart.
editor:
	@bash scripts/editor-hcl.sh

fmt:
	@terragrunt hcl fmt

fmt-check:
	@terragrunt hcl fmt --check

validate:
	@terragrunt run --all --non-interactive -- validate

tutorial-check:
	@python3 scripts/check-tutorial.py

# Disk space is tight on Cloud Shell: both targets only remove artifacts the
# next run re-creates. State files and Floci's data directory are never touched.
flush:
	@bash scripts/flush.sh

flush-docker:
	@bash scripts/flush.sh --docker

floci-start:
	@mkdir -p "$(HOME)/.local/share/terragrunt-workshop/floci"
	@$(FLOCI_COMPOSE) up --detach --wait --wait-timeout 60
	@ready=false; for attempt in {1..30}; do \
		if curl --noproxy '*' --fail --silent --show-error --max-time 3 \
			http://127.0.0.1:4566/_floci/init | grep -Eq '"ready"[[:space:]]*:[[:space:]]*true'; then \
			ready=true; break; \
		fi; \
		sleep 1; \
	done; \
	if [ "$$ready" != true ]; then \
		echo "Floci did not become ready; run make floci-logs." >&2; exit 1; \
	fi
	@ready=false; for attempt in {1..30}; do \
		if curl --noproxy '*' --fail --silent --show-error --max-time 3 \
			http://127.0.0.1:4500/api/health | grep -Eq '"status"[[:space:]]*:[[:space:]]*"ok"'; then \
			ready=true; break; \
		fi; \
		sleep 1; \
	done; \
	if [ "$$ready" != true ]; then \
		echo "Dashboard did not connect; run make floci-logs." >&2; exit 1; \
	fi
	@echo "Floci: http://127.0.0.1:4566  Dashboard: http://127.0.0.1:4500"

floci-status:
	@$(FLOCI_COMPOSE) ps

floci-logs:
	@$(FLOCI_COMPOSE) logs floci dashboard

floci-stop:
	@$(FLOCI_COMPOSE) stop

# mise.toml is the source of truth; this catches a version file edited on its
# own, which would pin the binaries for tenv/tfenv users only.
versions-check:
	@tf_want="$$(. scripts/lib.sh; pinned_version terraform)"; \
	tg_want="$$(. scripts/lib.sh; pinned_version terragrunt)"; \
	tf_have="$$(cat .terraform-version 2>/dev/null || true)"; \
	tg_have="$$(cat .terragrunt-version 2>/dev/null || true)"; \
	if [ "$$tf_have" != "$$tf_want" ] || [ "$$tg_have" != "$$tg_want" ]; then \
		echo "Version files drifted from mise.toml:"; \
		echo "  .terraform-version   $$tf_have (want $$tf_want)"; \
		echo "  .terragrunt-version  $$tg_have (want $$tg_want)"; \
		exit 1; \
	fi; \
	echo "Version files match mise.toml: terraform $$tf_want, terragrunt $$tg_want."
