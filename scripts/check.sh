#!/usr/bin/env bash
# Verify the tools this workshop needs are installed and new enough.
set -euo pipefail

# shellcheck source=scripts/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# `make bootstrap` installs here. Include it even when the interactive shell
# has not picked up the new PATH yet: that needs a new terminal or an export,
# and the check should still tell the truth in the meantime.
case ":${PATH}:" in
  ":${HOME}/.local/bin:"*) ;;
  *) PATH="${HOME}/.local/bin:${PATH}" ;;
esac
export PATH

ok=0

note() { printf '  %s\n' "$1"; }
pass() { printf '  \033[32mok\033[0m   %s\n' "$1"; }
fail() { printf '  \033[31mFAIL\033[0m %s\n' "$1"; ok=1; }

printf '\nChecking your workshop prerequisites...\n\n'

# tenv (the runtime for terraform and terragrunt) ---------------------------
if command -v tenv >/dev/null 2>&1; then
  if tenv_out="$(tenv version 2>&1)"; then
    pass "tenv $(printf '%s\n' "$tenv_out" | first_version) (runs terraform and terragrunt)"
  else
    fail "tenv at $(command -v tenv) failed: $(printf '%s\n' "$tenv_out" | head -1)"
  fi
else
  fail "tenv not found on PATH (also checked ~/.local/bin)"
fi

# Terraform ---------------------------------------------------------------
if command -v terraform >/dev/null 2>&1; then
  # Never let a broken binary abort the script with no explanation: capture
  # its output and report what actually happened.
  if tf_out="$(terraform version 2>&1)"; then
    tf_version="$(printf '%s\n' "$tf_out" | first_version)"
    if [ -z "$tf_version" ]; then
      fail "terraform at $(command -v terraform) printed no version: $(printf '%s\n' "$tf_out" | head -1)"
    elif version_ge "$tf_version" "$TGW_MIN_TERRAFORM"; then
      pass "terraform $tf_version (need >= $TGW_MIN_TERRAFORM)"
    else
      fail "terraform $tf_version is too old (need >= $TGW_MIN_TERRAFORM)"
    fi
  else
    fail "terraform at $(command -v terraform) failed: $(printf '%s\n' "$tf_out" | head -1)"
  fi
else
  fail "terraform not found on PATH (also checked ~/.local/bin)"
fi

# Terragrunt --------------------------------------------------------------
if command -v terragrunt >/dev/null 2>&1; then
  if tg_out="$(terragrunt --version 2>&1)"; then
    tg_version="$(printf '%s\n' "$tg_out" | first_version)"
    if [ -z "$tg_version" ]; then
      fail "terragrunt at $(command -v terragrunt) printed no version: $(printf '%s\n' "$tg_out" | head -1)"
    elif version_ge "$tg_version" "$TGW_MIN_TERRAGRUNT"; then
      pass "terragrunt $tg_version (need >= $TGW_MIN_TERRAGRUNT)"
    else
      fail "terragrunt $tg_version is too old (need >= $TGW_MIN_TERRAGRUNT)"
    fi
  else
    fail "terragrunt at $(command -v terragrunt) failed: $(printf '%s\n' "$tg_out" | head -1)"
  fi
else
  fail "terragrunt not found on PATH (also checked ~/.local/bin)"
fi

# OpenTofu is optional. Report it if present so the instructor knows.
if command -v tofu >/dev/null 2>&1 && tofu_out="$(tofu version 2>&1)"; then
  note "tofu $(printf '%s\n' "$tofu_out" | first_version) also found (we use terraform by default)"
fi

# git-delta compares two saved outputs in stop 3 of the tour.
# The workshop works without it, so this is a note, not a failure.
if command -v delta >/dev/null 2>&1 && delta_out="$(delta --version 2>&1)"; then
  pass "delta $(printf '%s\n' "$delta_out" | first_version) (diff viewer used by the tour)"
else
  note "delta not found; make bootstrap installs it (stop 3 of the tour uses it)"
fi

# Terragrunt's bare log format keeps the tour output readable. bootstrap saves
# it in the shell rc; a terminal opened before that does not have it yet.
if [ "${TG_LOG_FORMAT:-}" != "bare" ]; then
  note "TG_LOG_FORMAT is not 'bare' in this shell; make bootstrap saves it in your shell rc"
fi

# Version files are inputs to tenv/tfenv, not to the binaries themselves. When
# they disagree with what this shell runs, say so without failing the check:
# `make bootstrap` is a supported path that ignores the files.
check_version_file() {
  local file="$1" tool="$2" have="$3" want
  want="$(cat "${TGW_REPO_ROOT}/${file}" 2>/dev/null || true)"
  if [ -n "$want" ] && [ -n "$have" ] && [ "$want" != "$have" ]; then
    note "${file} pins ${want}, but this shell runs ${tool} ${have} (version files only bind through tenv/tfenv)"
  fi
}

check_version_file .terraform-version terraform "${tf_version:-}"
check_version_file .terragrunt-version terragrunt "${tg_version:-}"

# HCL syntax in the Cloud Shell editor. A convenience, so never a failure:
# the workshop works in a terminal without it.
if [ -d /google/devshell ] || [ -n "${CLOUD_SHELL:-}" ] || command -v cloudshell >/dev/null 2>&1; then
  editor_line="$(bash "${TGW_REPO_ROOT}/scripts/editor-hcl.sh" --check 2>/dev/null || true)"
  case "$editor_line" in
    *"  ok"*) pass "HCL syntax in the Cloud Shell editor (hashicorp.hcl)" ;;
    *) note "HCL syntax not installed in the Cloud Shell editor; make bootstrap adds it" ;;
  esac
fi

if [ "$ok" -ne 0 ]; then
  # shellcheck disable=SC2016  # backticks are literal text for the reader, not a command
  printf '\nOne or more checks failed. Run `make bootstrap` to install the pinned\n'
  printf 'versions, or see docs/platforms.md for cloud environments.\n\n'
  exit 1
fi

printf '\nYou are ready. Open cloudshell-tutorial.md.\n\n'
