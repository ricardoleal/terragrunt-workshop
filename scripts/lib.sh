#!/usr/bin/env bash
# Shared helpers for the workshop scripts.
# Sourced by scripts/check.sh and scripts/bootstrap.sh; not meant to be run.

# Guard against double-sourcing.
if [ -n "${__TGW_LIB_LOADED:-}" ]; then
  return 0
fi
__TGW_LIB_LOADED=1

TGW_REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export TGW_REPO_ROOT

# Minimum versions the workshop requires. Exported so the sourcing scripts
# and shellcheck both see them as used.
export TGW_MIN_TERRAFORM="1.6.0"
export TGW_MIN_TERRAGRUNT="1.0.0"

# tenv is the runtime for terraform and terragrunt: the `terraform` and
# `terragrunt` proxies in ~/.local/bin read .terraform-version and
# .terragrunt-version, then run the matching binary. bootstrap installs this
# version of the manager itself so every machine behaves the same.
export TGW_TENV_VERSION="4.15.1"

# tenv_root -> directory where tenv keeps the installed versions
tenv_root() {
  printf '%s\n' "${TENV_ROOT:-${HOME}/.tenv}"
}

# version_ge <actual> <required> -> exit 0 when actual >= required
version_ge() {
  awk -v a="$1" -v b="$2" 'BEGIN {
    na = split(a, A, "."); nb = split(b, B, ".")
    for (i = 1; i <= 3; i++) {
      ai = (i <= na ? A[i] : 0) + 0
      bi = (i <= nb ? B[i] : 0) + 0
      if (ai > bi) exit 0
      if (ai < bi) exit 1
    }
    exit 0
  }'
}

# first_version  (stdin -> first x.y.z on stdout)
first_version() {
  grep -Eo '[0-9]+\.[0-9]+\.[0-9]+' | head -1
}

# detect_os -> linux | darwin
detect_os() {
  case "$(uname -s)" in
    Linux) printf 'linux\n' ;;
    Darwin) printf 'darwin\n' ;;
    *) return 1 ;;
  esac
}

# detect_arch -> amd64 | arm64
detect_arch() {
  case "$(uname -m)" in
    x86_64 | amd64) printf 'amd64\n' ;;
    arm64 | aarch64) printf 'arm64\n' ;;
    *) return 1 ;;
  esac
}

# pinned_version <terraform|terragrunt> -> version from mise.toml
# mise.toml is the single source of truth, so the workshop, the installer and
# local developers never disagree about which version is current.
pinned_version() {
  local tool="$1" file="$TGW_REPO_ROOT/mise.toml"
  [ -f "$file" ] || return 1
  sed -n "s/^[[:space:]]*${tool}[[:space:]]*=[[:space:]]*\"\([^\"]*\)\".*/\1/p" "$file" | head -1
}

# sha256_of <file>
sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  else
    shasum -a 256 "$1" | awk '{print $1}'
  fi
}

# verify_checksum <checksums-file> <asset-name> <downloaded-file>
verify_checksum() {
  local sums="$1" asset="$2" file="$3" expected actual
  expected="$(awk -v f="$asset" '$NF == f {print $1; exit}' "$sums")"
  if [ -z "$expected" ]; then
    echo "checksum for $asset not found in $sums" >&2
    return 1
  fi
  actual="$(sha256_of "$file")"
  if [ "$expected" != "$actual" ]; then
    echo "checksum mismatch for $asset" >&2
    echo "  expected $expected" >&2
    echo "  actual   $actual" >&2
    return 1
  fi
}

# download <url> <destination>
download() {
  curl -fsSL --retry 3 --retry-delay 2 -o "$2" "$1"
}

# as_root <command...> — use sudo only when not already root
as_root() {
  if [ "$(id -u)" -eq 0 ]; then
    "$@"
  else
    sudo "$@"
  fi
}
