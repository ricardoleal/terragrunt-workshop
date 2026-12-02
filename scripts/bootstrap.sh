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

# Terragrunt's bare log format keeps Terraform's own output readable in a demo:
# no timestamps or level decoration around every line. Exported here for
# anything this script runs, and saved into the shell rc further down.
TG_LOG_FORMAT_WAS="${TG_LOG_FORMAT:-}"
export TG_LOG_FORMAT="${TG_LOG_FORMAT:-bare}"

BIN_DIR="${HOME}/.local/bin"
TF_VERSION="$(pinned_version terraform)"
TG_VERSION="$(pinned_version terragrunt)"
TF_VERSION="${TF_VERSION:-1.16.4}"
TG_VERSION="${TG_VERSION:-1.1.6}"
TENV_VERSION="${TGW_TENV_VERSION#v}"
TENV_STORE="$(tenv_root)"
# git-delta is not managed by tenv, so it is pinned here. The tour's
# path-functions stop saves two outputs and diffs them with it.
DELTA_VERSION="0.20.1"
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
# Set when we add TG_LOG_FORMAT to an rc file, for the same reason.
ENV_ADDED=0
# Set when we add the Terragrunt provider cache to an rc file.
CACHE_ADDED=0
TG_PROVIDER_CACHE_WAS="${TG_PROVIDER_CACHE:-}"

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

# Terragrunt's log decoration hides the Terraform output the tour is about, so
# the workshop shell runs with the bare format. Kept in its own marked block so
# it can be added to a shell rc that already has the PATH block.
env_block() {
  printf '%s\nexport TG_LOG_FORMAT=bare\n%s\n' \
    "# >>> terragrunt-workshop env >>>" \
    "# <<< terragrunt-workshop env <<<"
}

# Runs on every bootstrap, unlike persist_path: this is a workshop preference,
# not a side effect of installing something.
persist_env() {
  local marker="# >>> terragrunt-workshop env >>>"
  local rc found=0

  for rc in "${HOME}/.bashrc" "${HOME}/.zshrc"; do
    # Only touch shells the user actually has.
    [ -f "$rc" ] || continue
    found=1
    grep -qF "$marker" "$rc" && continue
    printf '\n' >>"$rc"
    env_block >>"$rc"
    ENV_ADDED=1
    step "set TG_LOG_FORMAT=bare in ${rc}"
  done

  if [ "$found" -eq 0 ]; then
    rc="${HOME}/.bashrc"
    env_block >"$rc"
    ENV_ADDED=1
    step "set TG_LOG_FORMAT=bare in ${rc}"
  fi
}

cache_block() {
  # shellcheck disable=SC2016
  printf '%s\nexport TG_PROVIDER_CACHE="${TG_PROVIDER_CACHE:-1}"\n%s\n' \
    "# >>> terragrunt-workshop provider-cache >>>" \
    "# <<< terragrunt-workshop provider-cache <<<"
}

remove_old_cache_setting() {
  local rc="$1" tmp
  grep -qF '# >>> terragrunt-workshop plugin-cache >>>' "$rc" || return 0
  # shellcheck disable=SC2016
  grep -qF 'export TF_PLUGIN_CACHE_DIR="$HOME/.terraform.d/plugin-cache"' "$rc" || return 0
  if [ -L "$rc" ]; then
    warn "${rc} is a symlink; remove the old workshop TF_PLUGIN_CACHE_DIR setting manually."
    return 0
  fi
  tmp="$(mktemp "${rc}.XXXXXX")"
  cp -p "$rc" "$tmp"
  awk '
    $0 == "# >>> terragrunt-workshop plugin-cache >>>" { in_block = 1 }
    in_block && $0 == "export TF_PLUGIN_CACHE_DIR=\"$HOME/.terraform.d/plugin-cache\"" { next }
    { print }
    $0 == "# <<< terragrunt-workshop plugin-cache <<<" { in_block = 0 }
  ' "$rc" >"$tmp"
  mv -f "$tmp" "$rc"
}

persist_cache() {
  local marker="# >>> terragrunt-workshop provider-cache >>>"
  local rc found=0

  for rc in "${HOME}/.bashrc" "${HOME}/.zshrc"; do
    [ -f "$rc" ] || continue
    found=1
    remove_old_cache_setting "$rc"
    grep -qF "$marker" "$rc" && continue
    printf '\n' >>"$rc"
    cache_block >>"$rc"
    CACHE_ADDED=1
    step "enabled Terragrunt provider caching in ${rc}"
  done

  if [ "$found" -eq 0 ]; then
    rc="${HOME}/.bashrc"
    cache_block >"$rc"
    CACHE_ADDED=1
    step "enabled Terragrunt provider caching in ${rc}"
  fi
}

root_alias_block() {
  printf '%s\n' \
    "# >>> terragrunt-workshop root-alias >>>" \
    "alias tgw-root='git rev-parse --show-toplevel'" \
    "# <<< terragrunt-workshop root-alias <<<"
}

persist_root_alias() {
  local marker="# >>> terragrunt-workshop root-alias >>>"
  local rc found=0

  for rc in "${HOME}/.bashrc" "${HOME}/.zshrc"; do
    [ -f "$rc" ] || continue
    found=1
    grep -qF "$marker" "$rc" && continue
    printf '\n' >>"$rc"
    root_alias_block >>"$rc"
    step "added tgw-root alias in ${rc}"
  done

  if [ "$found" -eq 0 ]; then
    rc="${HOME}/.bashrc"
    root_alias_block >"$rc"
    step "added tgw-root alias in ${rc}"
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

# delta publishes GoReleaser-style archives. Not every OS/arch has one; the
# workshop only needs the platforms it actually runs on.
delta_asset() {
  case "${OS}/${ARCH}" in
    linux/amd64) printf 'x86_64-unknown-linux-gnu\n' ;;
    linux/arm64) printf 'aarch64-unknown-linux-gnu\n' ;;
    darwin/arm64) printf 'aarch64-apple-darwin\n' ;;
    *) return 1 ;;
  esac
}

# SHA-256 of the archives above for the pinned DELTA_VERSION. Pinned so a
# replaced release asset cannot change what we install.
delta_sha256() {
  case "$1" in
    x86_64-unknown-linux-gnu) printf '%s\n' "50f08c879f84c81ceb220e476491a7f492d2c9c671e79918cc44badf961a6240" ;;
    aarch64-unknown-linux-gnu) printf '%s\n' "da7f4338f593572ff426ae153e0870e2fdc72729416eff551b40cdeb67940db8" ;;
    aarch64-apple-darwin) printf '%s\n' "bc1839cea69288d4673a24faffbb825d408ca907e0f7d33b1678c9e6cdd5e58e" ;;
    *) return 1 ;;
  esac
}

# git-delta is the diff viewer stop 3 of the tour uses to compare two saved
# outputs. A convenience like the editor extension: if it cannot be installed,
# warn and keep going, and say so in make check.
install_delta() {
  if command -v delta >/dev/null 2>&1; then
    pass "delta $(delta --version 2>/dev/null | first_version || true) already installed (diff viewer for the tour)"
    return
  fi

  local target asset base tmp
  if ! target="$(delta_asset)"; then
    warn "git-delta has no build for ${OS}/${ARCH}; stop 3 of the tour needs it"
    return
  fi

  asset="delta-${DELTA_VERSION}-${target}.tar.gz"
  base="https://github.com/dandavison/delta/releases/download/${DELTA_VERSION}"
  tmp="$(mktemp -d)"

  step "downloading git-delta ${DELTA_VERSION} (${target}, ~3 MB, one time)"
  if ! download "${base}/${asset}" "${tmp}/${asset}"; then
    rm -rf "$tmp"
    warn "could not download ${base}/${asset} — install git-delta by hand for the tour"
    return
  fi

  if [ "$(sha256_of "${tmp}/${asset}")" != "$(delta_sha256 "$target")" ]; then
    rm -rf "$tmp"
    warn "git-delta download failed checksum verification"
    return
  fi

  tar -xzf "${tmp}/${asset}" -C "$tmp"
  install -m 0755 "${tmp}/delta-${DELTA_VERSION}-${target}/delta" "${BIN_DIR}/delta"
  rm -rf "$tmp"

  persist_path
  INSTALLED_ANY=1
  pass "installed delta ${DELTA_VERSION} (${BIN_DIR}/delta)"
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

# Part 3 is optional and its emulator images are large. Pulling them in the
# background here means `make floci-start` later finds them already cached.
# Best effort: no Docker, no daemon, or a failed pull must not fail bootstrap.
prefetch_floci_images() {
  local image
  if ! command -v docker >/dev/null 2>&1 || ! docker info >/dev/null 2>&1; then
    step "docker is not available; part 3 pulls its images at make floci-start"
    return 0
  fi
  while IFS= read -r image; do
    docker pull --quiet "$image" >/dev/null 2>&1 &
  done < <(awk '/^[[:space:]]*image:[[:space:]]/ { print $2 }' "${TGW_REPO_ROOT}/floci.compose.yml")
  disown -a 2>/dev/null || true
  step "pulling the part 3 Floci images in the background"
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
install_delta

# Cloud Shell only: HCL syntax highlighting in the editor. A convenience, so
# a failure here must not fail the bootstrap.
bash "${TGW_REPO_ROOT}/scripts/editor-hcl.sh" || true

# The tour reads much better without Terragrunt's log decoration.
persist_env

# Providers are cached once instead of once per unit.
persist_cache

# Provide a short interactive alias for the current Git checkout.
persist_root_alias

# Warm the Docker image cache for the optional part 3.
prefetch_floci_images

# Final word --------------------------------------------------------------
bash "${TGW_REPO_ROOT}/scripts/check.sh"

if [ "$INSTALLED_ANY" -eq 1 ] && [ "$PATH_HAD_BIN" -eq 0 ]; then
  printf '  !!   %s is not on PATH in this terminal yet.\n' "$BIN_DIR"
  printf '       New terminals pick it up from your shell rc. To use it here:\n\n'
  # shellcheck disable=SC2016
  printf '         export PATH="$HOME/.local/bin:$PATH"\n\n'
fi

if [ "$ENV_ADDED" -eq 1 ] && [ "$TG_LOG_FORMAT_WAS" != "bare" ]; then
  printf '  !!   TG_LOG_FORMAT=bare is saved for new terminals.\n'
  printf '       To get the quiet Terragrunt logs in this one:\n\n'
  # shellcheck disable=SC2016
  printf '         export TG_LOG_FORMAT=bare\n\n'
fi

if [ "$CACHE_ADDED" -eq 1 ] && [ -z "$TG_PROVIDER_CACHE_WAS" ]; then
  printf '  !!   TG_PROVIDER_CACHE=1 is saved for new terminals.\n'
  printf '       To enable it in this one:\n\n'
  # shellcheck disable=SC2016
  printf '         export TG_PROVIDER_CACHE=1\n\n'
fi

if [ -n "${TF_PLUGIN_CACHE_DIR:-}" ]; then
  warn "TF_PLUGIN_CACHE_DIR is set in this shell; unset it before Terragrunt runs."
fi

printf '  ..   tgw-root is available after reloading your updated shell startup file.\n'
