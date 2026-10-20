SHELL := /bin/bash

# `make bootstrap` installs the tools here. Put that directory first so every
# target works even in a shell that has not re-read its rc file since the
# install (a new PATH only reaches new terminals).
export PATH := $(HOME)/.local/bin:$(PATH)

# `make solution CH=04` restores live/ to the end of chapter 4.
CH ?=

.PHONY: help bootstrap check fmt fmt-check validate solution clean tutorial-check \
	versions-check emulator emulator-down emulator-status emulator-ls

help:
	@echo ""
	@echo "  make bootstrap        install tenv + the pinned terraform/terragrunt"
	@echo "  make check            verify tenv, terraform and terragrunt"
	@echo "  make fmt              format every terragrunt.hcl file"
	@echo "  make fmt-check        fail if anything is unformatted (used by CI)"
	@echo "  make validate         validate the reference solution"
	@echo "  make versions-check   fail if .terraform-version/.terragrunt-version"
	@echo "                        drift from mise.toml"
	@echo "  make tutorial-check   validate the Cloud Shell sidebar snippets"
	@echo "  make solution CH=04   reset live/ to the end of chapter 04"
	@echo "                        chapters: 02, 03, 04, 05, 06"
	@echo "  make emulator         start the local S3 emulator for chapter 6"
	@echo "                        (installs fakecloud + s5cmd on first use)"
	@echo "  make emulator-ls      list the objects in the state bucket"
	@echo "  make emulator-status  show whether the emulator is running"
	@echo "  make emulator-down    stop the emulator (state stays on disk)"
	@echo "  make clean            remove caches and state files"
	@echo ""

bootstrap:
	@bash scripts/bootstrap.sh

check:
	@bash scripts/check.sh

fmt:
	@terragrunt hcl fmt

fmt-check:
	@terragrunt hcl fmt --check

validate:
	@cd solutions/05-final && terragrunt run --all --non-interactive -- validate

tutorial-check:
	@python3 scripts/check-tutorial.py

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

# Restore live/ from a chapter snapshot. This DELETES local changes in live/.
solution:
	@if [ -z "$(CH)" ]; then \
		echo "usage: make solution CH=02|03|04|05|06"; exit 1; \
	fi
	@src=$$(ls -d solutions/$(CH)-* 2>/dev/null | head -1); \
	if [ -z "$$src" ]; then \
		echo "no solution found for CH=$(CH)"; exit 1; \
	fi; \
	echo "Restoring live/ from $$src (local changes in live/ will be lost)"; \
	if command -v rsync >/dev/null 2>&1; then \
		rsync -a --delete "$$src"/ live/; \
	else \
		find live -mindepth 1 -maxdepth 1 -exec rm -rf {} +; \
		cp -R "$$src"/. live/; \
	fi; \
	echo "Done."

emulator:
	@bash scripts/emulator.sh up

emulator-down:
	@bash scripts/emulator.sh down

emulator-status:
	@bash scripts/emulator.sh status

emulator-ls:
	@bash scripts/emulator.sh ls

clean:
	@find . -name .terragrunt-cache -type d -prune -exec rm -rf {} + 2>/dev/null || true
	@find . -name .terraform -type d -prune -exec rm -rf {} + 2>/dev/null || true
	@find . -name '.terraform.lock.hcl' -delete 2>/dev/null || true
	@find . -name '*.tfstate' -delete 2>/dev/null || true
	@find . -name '*.tfstate.*' -delete 2>/dev/null || true
	@echo "Removed caches and state files."
