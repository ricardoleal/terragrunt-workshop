#!/usr/bin/env bash
# Verify the tools this workshop needs are installed and new enough.
set -euo pipefail

# shellcheck source=scripts/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

ok=0

note() { printf '  %s\n' "$1"; }
pass() { printf '  \033[32mok\033[0m   %s\n' "$1"; }
fail() { printf '  \033[31mFAIL\033[0m %s\n' "$1"; ok=1; }

printf '\nChecking your workshop prerequisites...\n\n'

if command -v terraform >/dev/null 2>&1; then
  tf_version="$(terraform version | first_version)"
  if version_ge "$tf_version" "$TGW_MIN_TERRAFORM"; then
    pass "terraform $tf_version (need >= $TGW_MIN_TERRAFORM)"
  else
    fail "terraform $tf_version is too old (need >= $TGW_MIN_TERRAFORM)"
  fi
else
  fail "terraform not found on PATH"
fi

if command -v terragrunt >/dev/null 2>&1; then
  tg_version="$(terragrunt --version | first_version)"
  if version_ge "$tg_version" "$TGW_MIN_TERRAGRUNT"; then
    pass "terragrunt $tg_version (need >= $TGW_MIN_TERRAGRUNT)"
  else
    fail "terragrunt $tg_version is too old (need >= $TGW_MIN_TERRAGRUNT)"
  fi
else
  fail "terragrunt not found on PATH"
fi

# OpenTofu is optional. Report it if present so the instructor knows.
if command -v tofu >/dev/null 2>&1; then
  note "tofu $(tofu version | first_version) also found (we use terraform by default)"
fi

if [ "$ok" -ne 0 ]; then
  # shellcheck disable=SC2016  # backticks are literal text for the reader, not a command
  printf '\nOne or more checks failed. Run `make bootstrap` to install the pinned\n'
  printf 'versions, or see docs/platforms.md for cloud environments.\n\n'
  exit 1
fi

printf '\nYou are ready. Open docs/00-the-problem.md.\n\n'
