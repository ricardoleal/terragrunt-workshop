SHELL := /bin/bash

# `make bootstrap` installs the tools here. Put that directory first so every
# target works even in a shell that has not re-read its rc file since the
# install (a new PATH only reaches new terminals).
export PATH := $(HOME)/.local/bin:$(PATH)

# `make solution CH=04` restores live/ to the end of chapter 4.
CH ?=

.PHONY: help bootstrap check fmt fmt-check validate solution clean tutorial-check \
	emulator emulator-down emulator-status emulator-ls

help:
	@echo ""
	@echo "  make bootstrap        install the pinned terraform + terragrunt"
	@echo "  make check            verify terraform + terragrunt versions"
	@echo "  make fmt              format every terragrunt.hcl file"
	@echo "  make fmt-check        fail if anything is unformatted (used by CI)"
	@echo "  make validate         validate the reference solution"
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
