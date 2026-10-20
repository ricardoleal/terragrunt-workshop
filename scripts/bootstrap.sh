#!/usr/bin/env bash
# Install the pinned Terraform and Terragrunt versions into $HOME/.local/bin.
#
# Safe to run any number of times: it only downloads when a tool is missing or
# older than the workshop minimum. Used by local machines, Google Cloud Shell
# and Cloud Workstations alike.
set -euo pipefail

# shellcheck source=scripts/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

BIN_DIR="${HOME}/.local/bin"
TF_VERSION="$(pinned_version terraform)"
TG_VERSION="$(pinned_version terragrunt)"
TF_VERSION="${TF_VERSION:-1.16.4}"
TG_VERSION="${TG_VERSION:-1.1.6}"

step() { printf '  ..   %s\n' "$1"; }
pass() { printf '  ok   %s\n' "$1"; }
warn() { printf '  !!   %s\n' "$1"; }
die() {
  printf '\n  FAIL %s\n\n' "$1" >&2
  exit 1
}

ensure_path() {
  mkdir -p "$BIN_DIR"

  case ":${PATH}:" in
    *":${BIN_DIR}:"*) ;;
    *) export PATH="${BIN_DIR}:${PATH}" ;;
  esac
}

# The exact lines we add to a shell rc file. printf keeps $HOME literal on
# purpose: the file must expand it later, not now.
path_block() {
  # shellcheck disable=SC2016
  printf '%s\nexport PATH="$HOME/.local/bin:$PATH"\n%s\n' \
    "# >>> terragrunt-workshop bootstrap >>>" \
    "# <<< terragrunt-workshop bootstrap <<<"
}

# Only called after we actually install something, so people who already have
# the tools never get their dotfiles edited.
persist_path() {
  local marker="# >>> terragrunt-workshop bootstrap >>>"
  local rc found=0 created=0

  for rc in "${HOME}/.bashrc" "${HOME}/.zshrc"; do
    # Only touch shells the user actually has.
    [ -f "$rc" ] || continue
    found=1
    grep -qF "$marker" "$rc" && continue
    printf '\n' >>"$rc"
    path_block >>"$rc"
    created=1
  done

  # Brand new container with no rc files at all: leave something behind.
  if [ "$found" -eq 0 ]; then
    rc="${HOME}/.bashrc"
    path_block >"$rc"
    created=1
  fi

  if [ "$created" -eq 1 ]; then
    warn "added ${BIN_DIR} to PATH in your shell rc (takes effect in new shells; this one is already updated)"
  fi
}

ensure_command() {
  local cmd="$1" pkg="${2:-$1}"
  command -v "$cmd" >/dev/null 2>&1 && return 0
  if command -v apt-get >/dev/null 2>&1; then
    step "installing ${pkg} (needed to download the tools)"
    as_root apt-get update -qq
    as_root apt-get install -y -qq "$pkg" >/dev/null
  else
    die "'${cmd}' is missing and I cannot install it automatically. Install it and retry."
  fi
}

install_terraform() {
  local zip="terraform_${TF_VERSION}_${OS}_${ARCH}.zip"
  local base="https://releases.hashicorp.com/terraform/${TF_VERSION}"
  local tmp
  tmp="$(mktemp -d)"

  step "downloading terraform ${TF_VERSION} (${OS}/${ARCH}, ~30 MB)"
  download "${base}/terraform_${TF_VERSION}_SHA256SUMS" "${tmp}/SHA256SUMS" ||
    { rm -rf "$tmp"; die "could not download ${base}/terraform_${TF_VERSION}_SHA256SUMS — is outbound HTTPS to releases.hashicorp.com allowed?"; }
  download "${base}/${zip}" "${tmp}/${zip}" ||
    { rm -rf "$tmp"; die "could not download ${base}/${zip}"; }

  verify_checksum "${tmp}/SHA256SUMS" "$zip" "${tmp}/${zip}" ||
    { rm -rf "$tmp"; die "terraform download failed checksum verification"; }

  unzip -q -o "${tmp}/${zip}" -d "$tmp"
  install -m 0755 "${tmp}/terraform" "${BIN_DIR}/terraform"
  rm -rf "$tmp"
  persist_path
}

install_terragrunt() {
  local asset="terragrunt_${OS}_${ARCH}"
  local base="https://github.com/gruntwork-io/terragrunt/releases/download/v${TG_VERSION}"
  local tmp
  tmp="$(mktemp -d)"

  step "downloading terragrunt v${TG_VERSION} (${OS}/${ARCH}, ~20 MB)"
  download "${base}/SHA256SUMS" "${tmp}/SHA256SUMS" ||
    { rm -rf "$tmp"; die "could not download ${base}/SHA256SUMS — is outbound HTTPS to github.com allowed?"; }
  download "${base}/${asset}" "${tmp}/${asset}" ||
    { rm -rf "$tmp"; die "could not download ${base}/${asset}"; }

  verify_checksum "${tmp}/SHA256SUMS" "$asset" "${tmp}/${asset}" ||
    { rm -rf "$tmp"; die "terragrunt download failed checksum verification"; }

  install -m 0755 "${tmp}/${asset}" "${BIN_DIR}/terragrunt"
  rm -rf "$tmp"
  persist_path
}

printf '\nPreparing this machine for the Terragrunt workshop...\n\n'

OS="$(detect_os)" || die "unsupported operating system: $(uname -s)"
ARCH="$(detect_arch)" || die "unsupported architecture: $(uname -m)"

ensure_path
ensure_command curl
ensure_command unzip

# Terraform ---------------------------------------------------------------
current=""
if command -v terraform >/dev/null 2>&1; then
  # A broken shim (asdf/mise with nothing installed) exits non-zero; treat it
  # as "not installed" instead of aborting the whole script.
  current="$(terraform version 2>/dev/null | first_version || true)"
fi

if [ -n "$current" ] && version_ge "$current" "$TGW_MIN_TERRAFORM"; then
  pass "terraform ${current} already installed ($(command -v terraform))"
else
  if [ -n "$current" ]; then
    warn "terraform ${current} is older than ${TGW_MIN_TERRAFORM}"
  fi
  install_terraform
  pass "terraform $(terraform version | first_version) installed to ${BIN_DIR}"
fi

# Terragrunt --------------------------------------------------------------
current=""
if command -v terragrunt >/dev/null 2>&1; then
  current="$(terragrunt --version 2>/dev/null | first_version || true)"
fi

if [ -n "$current" ] && version_ge "$current" "$TGW_MIN_TERRAGRUNT"; then
  pass "terragrunt ${current} already installed ($(command -v terragrunt))"
else
  if [ -n "$current" ]; then
    warn "terragrunt ${current} is older than ${TGW_MIN_TERRAGRUNT}"
  fi
  install_terragrunt
  pass "terragrunt $(terragrunt --version | first_version) installed to ${BIN_DIR}"
fi

# Final word --------------------------------------------------------------
bash "${TGW_REPO_ROOT}/scripts/check.sh"
