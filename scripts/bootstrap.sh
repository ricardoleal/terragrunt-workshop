#!/usr/bin/env bash
# Make tenv the runtime for Terraform and Terragrunt, then put the pinned
# versions into tenv's store.
#
# tenv is a version manager: the `terraform` and `terragrunt` proxies in
# ~/.local/bin read .terraform-version and .terragrunt-version from the working
# directory (or its parents) and run the matching binary from $TENV_ROOT.
#
# This script:
#   1. installs a pinned, checksum-verified tenv into ~/.local/bin, together
#      with the terraform and terragrunt proxies it ships;
#   2. seeds the pinned Terraform and Terragrunt releases into tenv's store
#      straight from the vendors' download URLs, so no GitHub API call is
#      needed (a room of attendees would exhaust the anonymous rate limit);
#   3. checks that both proxies resolve to those versions.
#
# Safe to run any number of times: it only downloads what is missing. Used by
# local machines, Google Cloud Shell and Cloud Workstations alike.
set -euo pipefail

# shellcheck source=scripts/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

BIN_DIR="${HOME}/.local/bin"
TF_VERSION="$(pinned_version terraform)"
TG_VERSION="$(pinned_version terragrunt)"
TF_VERSION="${TF_VERSION:-1.16.4}"
TG_VERSION="${TG_VERSION:-1.1.6}"
TENV_VERSION="${TGW_TENV_VERSION#v}"
TENV_STORE="$(tenv_root)"
# Written after a successful tenv install. Its absence means an older bootstrap
# left real terraform/terragrunt binaries here that must be replaced.
TENV_MARKER="${BIN_DIR}/.tenv-workshop"

# Remember whether the shell that called us already knew about BIN_DIR. We can
# export PATH for this process, but not for the terminal the user is typing in.
PATH_HAD_BIN=0
case ":${PATH}:" in
  *":${BIN_DIR}:"*) PATH_HAD_BIN=1 ;;
esac

# Set when we install something, so the closing hint only appears when there is
# something new to pick up.
INSTALLED_ANY=0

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
    ":${BIN_DIR}:"*) ;;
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
  local rc found=0

  for rc in "${HOME}/.bashrc" "${HOME}/.zshrc"; do
    # Only touch shells the user actually has.
    [ -f "$rc" ] || continue
    found=1
    grep -qF "$marker" "$rc" && continue
    printf '\n' >>"$rc"
    path_block >>"$rc"
    step "added ${BIN_DIR} to PATH in ${rc}"
  done

  # Brand new container with no rc files at all: leave something behind.
  if [ "$found" -eq 0 ]; then
    rc="${HOME}/.bashrc"
    path_block >"$rc"
    step "added ${BIN_DIR} to PATH in ${rc}"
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

# tenv publishes its archives per OS/arch with GoReleaser-style names.
tenv_os_label() {
  case "$OS" in
    darwin) printf 'Darwin\n' ;;
    linux) printf 'Linux\n' ;;
    *) die "tenv has no archive for ${OS}" ;;
  esac
}

tenv_arch_label() {
  case "$ARCH" in
    amd64) printf 'x86_64\n' ;;
    arm64) printf 'arm64\n' ;;
    *) die "tenv has no archive for ${ARCH}" ;;
  esac
}

install_tenv() {
  # The marker makes this idempotent and also replaces terraform/terragrunt
  # binaries installed by older versions of this script: from here on, both
  # names must be tenv proxies.
  if [ -x "${BIN_DIR}/tenv" ] &&
    [ "$(cat "$TENV_MARKER" 2>/dev/null || true)" = "$TENV_VERSION" ] &&
    [ -x "${BIN_DIR}/terraform" ] && [ -x "${BIN_DIR}/terragrunt" ]; then
    pass "tenv ${TENV_VERSION} already installed (terraform and terragrunt proxies)"
    return
  fi

  local asset base tmp
  asset="tenv_v${TENV_VERSION}_$(tenv_os_label)_$(tenv_arch_label).tar.gz"
  base="https://github.com/tofuutils/tenv/releases/download/v${TENV_VERSION}"
  tmp="$(mktemp -d)"

  step "downloading tenv ${TENV_VERSION} ($(tenv_os_label)/$(tenv_arch_label), ~13 MB, one time)"
  download "${base}/tenv_v${TENV_VERSION}_checksums.txt" "${tmp}/checksums.txt" ||
    { rm -rf "$tmp"; die "could not download ${base}/tenv_v${TENV_VERSION}_checksums.txt — is outbound HTTPS to github.com allowed?"; }
  download "${base}/${asset}" "${tmp}/${asset}" ||
    { rm -rf "$tmp"; die "could not download ${base}/${asset}"; }

  verify_checksum "${tmp}/checksums.txt" "$asset" "${tmp}/${asset}" ||
    { rm -rf "$tmp"; die "tenv download failed checksum verification"; }

  tar -xzf "${tmp}/${asset}" -C "${tmp}"

  # The archive ships one binary per tool; the small terraform/terragrunt ones
  # are the proxies. Overwriting a real binary here is deliberate.
  install -m 0755 "${tmp}/tenv" "${BIN_DIR}/tenv"
  install -m 0755 "${tmp}/terraform" "${BIN_DIR}/terraform"
  install -m 0755 "${tmp}/terragrunt" "${BIN_DIR}/terragrunt"
  printf '%s' "$TENV_VERSION" >"$TENV_MARKER"
  rm -rf "$tmp"

  persist_path
  INSTALLED_ANY=1
  pass "installed tenv ${TENV_VERSION} and its terraform/terragrunt proxies"
}

seed_terraform() {
  local dest="${TENV_STORE}/Terraform/${TF_VERSION}/terraform"
  local zip base tmp

  if [ -x "$dest" ] && [ "$("$dest" version 2>/dev/null | first_version || true)" = "$TF_VERSION" ]; then
    pass "terraform ${TF_VERSION} already in tenv's store (${TENV_STORE})"
    return
  fi

  zip="terraform_${TF_VERSION}_${OS}_${ARCH}.zip"
  base="https://releases.hashicorp.com/terraform/${TF_VERSION}"
  tmp="$(mktemp -d)"

  step "seeding terraform ${TF_VERSION} into tenv (${OS}/${ARCH}, ~30 MB, one time)"
  download "${base}/terraform_${TF_VERSION}_SHA256SUMS" "${tmp}/SHA256SUMS" ||
    { rm -rf "$tmp"; die "could not download ${base}/terraform_${TF_VERSION}_SHA256SUMS — is outbound HTTPS to releases.hashicorp.com allowed?"; }
  download "${base}/${zip}" "${tmp}/${zip}" ||
    { rm -rf "$tmp"; die "could not download ${base}/${zip}"; }

  verify_checksum "${tmp}/SHA256SUMS" "$zip" "${tmp}/${zip}" ||
    { rm -rf "$tmp"; die "terraform download failed checksum verification"; }

  unzip -q -o "${tmp}/${zip}" -d "$tmp"
  mkdir -p "${TENV_STORE}/Terraform/${TF_VERSION}"
  install -m 0755 "${tmp}/terraform" "$dest"
  rm -rf "$tmp"

  INSTALLED_ANY=1
  pass "terraform ${TF_VERSION} seeded in ${TENV_STORE}"
}

seed_terragrunt() {
  local dest="${TENV_STORE}/Terragrunt/${TG_VERSION}/terragrunt"
  local asset base tmp

  if [ -x "$dest" ] && [ "$("$dest" --version 2>/dev/null | first_version || true)" = "$TG_VERSION" ]; then
    pass "terragrunt ${TG_VERSION} already in tenv's store (${TENV_STORE})"
    return
  fi

  asset="terragrunt_${OS}_${ARCH}"
  base="https://github.com/gruntwork-io/terragrunt/releases/download/v${TG_VERSION}"
  tmp="$(mktemp -d)"

  step "seeding terragrunt ${TG_VERSION} into tenv (${OS}/${ARCH}, ~20 MB, one time)"
  download "${base}/SHA256SUMS" "${tmp}/SHA256SUMS" ||
    { rm -rf "$tmp"; die "could not download ${base}/SHA256SUMS — is outbound HTTPS to github.com allowed?"; }
  download "${base}/${asset}" "${tmp}/${asset}" ||
    { rm -rf "$tmp"; die "could not download ${base}/${asset}"; }

  verify_checksum "${tmp}/SHA256SUMS" "$asset" "${tmp}/${asset}" ||
    { rm -rf "$tmp"; die "terragrunt download failed checksum verification"; }

  mkdir -p "${TENV_STORE}/Terragrunt/${TG_VERSION}"
  install -m 0755 "${tmp}/${asset}" "$dest"
  rm -rf "$tmp"

  INSTALLED_ANY=1
  pass "terragrunt ${TG_VERSION} seeded in ${TENV_STORE}"
}

# Run the proxies exactly as an attendee will: from this repository, with the
# version files present.
verify_proxies() {
  local out got

  export PATH="${BIN_DIR}:${PATH}"

  if ! out="$("${BIN_DIR}/terraform" version 2>&1)"; then
    die "tenv could not run terraform ${TF_VERSION}: $(printf '%s\n' "$out" | tail -1)"
  fi
  got="$(printf '%s\n' "$out" | first_version)"
  if [ "$got" != "$TF_VERSION" ]; then
    die "terraform resolved to ${got}, expected ${TF_VERSION}. Check .terraform-version and that ${TENV_STORE} is writable."
  fi
  pass "terraform ${got} runs through tenv (${BIN_DIR}/terraform)"

  if ! out="$("${BIN_DIR}/terragrunt" --version 2>&1)"; then
    die "tenv could not run terragrunt ${TG_VERSION}: $(printf '%s\n' "$out" | tail -1)"
  fi
  got="$(printf '%s\n' "$out" | first_version)"
  if [ "$got" != "$TG_VERSION" ]; then
    die "terragrunt resolved to ${got}, expected ${TG_VERSION}. Check .terragrunt-version and that ${TENV_STORE} is writable."
  fi
  pass "terragrunt ${got} runs through tenv (${BIN_DIR}/terragrunt)"
}

printf '\nPreparing this machine for the Terragrunt workshop...\n\n'

OS="$(detect_os)" || die "unsupported operating system: $(uname -s)"
ARCH="$(detect_arch)" || die "unsupported architecture: $(uname -m)"

ensure_path
ensure_command curl
ensure_command unzip
ensure_command tar

install_tenv
seed_terraform
seed_terragrunt
verify_proxies

# Final word --------------------------------------------------------------
bash "${TGW_REPO_ROOT}/scripts/check.sh"

if [ "$INSTALLED_ANY" -eq 1 ] && [ "$PATH_HAD_BIN" -eq 0 ]; then
  printf '  !!   %s is not on PATH in this terminal yet.\n' "$BIN_DIR"
  printf '       New terminals pick it up from your shell rc. To use it here:\n\n'
  # shellcheck disable=SC2016
  printf '         export PATH="$HOME/.local/bin:$PATH"\n\n'
fi
