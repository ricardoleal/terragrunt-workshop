#!/usr/bin/env bash
# Give the Cloud Shell editor HCL syntax highlighting.
#
# The Cloud Shell editor is Code OSS, which installs extensions from the
# Open VSX registry. Its UI can do that in a few clicks, but the workshop
# wants `make bootstrap` to leave an attendee with working .hcl files and
# nothing to remember. So this script:
#
#   1. does nothing outside Cloud Shell (your own editor is your business);
#   2. downloads the pinned HashiCorp HCL extension from Open VSX and checks
#      its SHA-256, the same trust model as the other downloads here;
#   3. installs it with the editor's CLI when the VM has one, otherwise into
#      the extension directory the editor scans;
#   4. survives a VM restart by leaving a marked block in
#      ~/.customize_environment, because the editor's directories live
#      outside the persistent $HOME disk.
#
# Never fatal: a missing editor or a blocked download must not stop the
# workshop. `--check` only reports; it changes nothing.
set -euo pipefail

# shellcheck source=scripts/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

EXT_ID="hashicorp.hcl"
EXT_VERSION="0.5.0"
# Open VSX publishes the VSIX and its SHA-256 sidecar; the hash is pinned here
# so a compromised download cannot change what we install.
EXT_SHA256="09fc9348908c4c8283572bc4ec9f452907d72abc1008e328051f76d0232804e3"
EXT_URL="https://open-vsx.org/api/hashicorp/hcl/${EXT_VERSION}/file/hashicorp.hcl-${EXT_VERSION}.vsix"

CACHE_DIR="${XDG_DATA_HOME:-${HOME}/.local/share}/terragrunt-workshop/extensions"
VSIX="${CACHE_DIR}/${EXT_ID}-${EXT_VERSION}.vsix"
MARKER_BEGIN="# >>> terragrunt-workshop: HCL in the Cloud Shell editor >>>"
MARKER_END="# <<< terragrunt-workshop: HCL in the Cloud Shell editor <<<"

MODE="install"
QUIET=0
for arg in "$@"; do
  case "$arg" in
    --check) MODE="check" ;;
    --quiet) QUIET=1 ;;
    -h | --help)
      printf 'usage: %s [--check] [--quiet]\n' "$(basename "$0")"
      exit 0
      ;;
    *) ;;
  esac
done

step() { [ "$QUIET" -eq 1 ] || printf '  ..   %s\n' "$1"; }
pass() { [ "$QUIET" -eq 1 ] || printf '  ok   %s\n' "$1"; }
warn() { [ "$QUIET" -eq 1 ] || printf '  !!   %s\n' "$1"; }
say() { [ "$QUIET" -eq 1 ] || printf '%s\n' "$1"; }

# Cloud Shell itself. Everywhere else we stay out of the way.
in_cloud_shell() {
  [ -d "/google/devshell" ] || [ -n "${CLOUD_SHELL:-}" ] || command -v cloudshell >/dev/null 2>&1
}

# A CLI that can install an extension, if this image ships one.
editor_cli() {
  local candidate
  for candidate in code code-oss codium; do
    if command -v "$candidate" >/dev/null 2>&1; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  return 1
}

# Directories the editor scans for extensions, most specific first. The
# override exists so the install path can be tested outside Cloud Shell.
extension_dir() {
  local candidate
  if [ -n "${TGW_EDITOR_PLUGINS_DIR:-}" ]; then
    mkdir -p "${TGW_EDITOR_PLUGINS_DIR}"
    printf '%s\n' "${TGW_EDITOR_PLUGINS_DIR}"
    return 0
  fi
  for candidate in \
    "/google/devshell/editor/code-oss/extensions" \
    "/google/devshell/editor/theia/plugins" \
    "${HOME}/.codeoss/extensions" \
    "${HOME}/.vscode-oss/extensions" \
    "${HOME}/.local/share/code-server/extensions"; do
    if [ -d "$candidate" ]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  return 1
}

installed_in() {
  local dir="$1"
  [ -f "${dir}/hashicorp.hcl/package.json" ] || [ -f "${dir}/${EXT_ID}-${EXT_VERSION}/package.json" ]
}

# Reinstall after the VM is discarded. ~/.customize_environment runs as root
# on every boot; the editor's own directories are not on the persistent disk.
persist_for_next_boot() {
  local rc="${HOME}/.customize_environment" script
  script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"

  if [ -f "$rc" ] && grep -qF "$MARKER_BEGIN" "$rc"; then
    return 0
  fi

  {
    printf '\n%s\n' "$MARKER_BEGIN"
    # shellcheck disable=SC2016  # $HOME stays literal: it is for the reader
    printf '# The editor directory is outside $HOME, so reinstall it each boot.\n'
    printf '%s --quiet >/dev/null 2>&1 || true\n' "$script"
    printf '%s\n' "$MARKER_END"
  } >> "$rc"
  chmod +x "$rc" 2>/dev/null || true
  step "added the editor step to ~/.customize_environment (runs on each boot)"
}

download_vsix() {
  if [ -f "$VSIX" ] && [ "$(sha256_of "$VSIX")" = "$EXT_SHA256" ]; then
    step "using the cached ${EXT_ID} ${EXT_VERSION} VSIX"
    return 0
  fi

  mkdir -p "$CACHE_DIR"
  step "downloading ${EXT_ID} ${EXT_VERSION} from Open VSX (~1 MB, one time)"
  if ! download "$EXT_URL" "${VSIX}.part"; then
    rm -f "${VSIX}.part"
    return 1
  fi
  if [ "$(sha256_of "${VSIX}.part")" != "$EXT_SHA256" ]; then
    rm -f "${VSIX}.part"
    warn "${EXT_ID} failed checksum verification"
    return 1
  fi
  mv "${VSIX}.part" "$VSIX"
}

install_unpacked() {
  local dir="$1" tmp
  tmp="$(mktemp -d)"
  # A VSIX keeps the payload under extension/; the editor wants package.json
  # at the top of its own directory, which is what --install-extension does.
  unzip -q "$VSIX" 'extension/*' -d "$tmp" || { rm -rf "$tmp"; return 1; }

  # /google/... belongs to root; only reach for sudo when the directory is not
  # writable, and never wait on a password prompt from a convenience step.
  if [ -w "$dir" ]; then
    rm -rf "${dir}/hashicorp.hcl"
    mkdir -p "${dir}/hashicorp.hcl"
    cp -R "${tmp}/extension/." "${dir}/hashicorp.hcl/"
  elif sudo -n true 2>/dev/null; then
    sudo -n rm -rf "${dir}/hashicorp.hcl"
    sudo -n mkdir -p "${dir}/hashicorp.hcl"
    sudo -n cp -R "${tmp}/extension/." "${dir}/hashicorp.hcl/"
  else
    rm -rf "$tmp"
    return 1
  fi

  rm -rf "$tmp"
}

report_missing() {
  say "  !!   no HCL syntax yet: install \"HashiCorp HCL\" (hashicorp.hcl) from the"
  say "       Extensions panel, or re-run make bootstrap inside Cloud Shell."
}

main() {
  if ! in_cloud_shell; then
    if [ "$MODE" = "install" ] && [ "$QUIET" -eq 0 ] && [ -z "${TGW_EDITOR_PLUGINS_DIR:-}" ]; then
      say "  --   not Cloud Shell, skipping editor extensions"
    fi
    return 0
  fi

  local cli dir
  cli="$(editor_cli || true)"
  dir="$(extension_dir || true)"

  if [ "$MODE" = "check" ]; then
    if { [ -n "$dir" ] && installed_in "$dir"; } ||
      { [ -n "$cli" ] && "$cli" --list-extensions 2>/dev/null | grep -qx "$EXT_ID"; }; then
      say "  ok   $(printf 'HCL syntax for the Cloud Shell editor (%s)' "$EXT_ID")"
    elif [ -n "$dir" ] || [ -n "$cli" ]; then
      say "  !!   HCL syntax not installed in the editor; run make bootstrap"
    else
      say "  !!   could not find the Cloud Shell editor; install $EXT_ID by hand"
    fi
    return 0
  fi

  if [ -n "$dir" ] && installed_in "$dir"; then
    pass "${EXT_ID} already installed in ${dir}"
    return 0
  fi

  download_vsix || {
    warn "could not download ${EXT_ID}; HCL files stay plain text"
    return 0
  }

  # The extension directory is the unambiguous target: it is the one the
  # Cloud Shell editor itself scans. The CLI is a fallback for images that
  # ship one and no readable directory.
  if [ -n "$dir" ]; then
    if install_unpacked "$dir"; then
      pass "${EXT_ID} installed in ${dir} — reload the editor window"
      case "$dir" in
        "${HOME}"/*) ;;
        *) persist_for_next_boot ;;
      esac
      return 0
    fi
    warn "could not write ${dir}; trying the editor CLI"
  fi

  if [ -n "$cli" ] && "$cli" --list-extensions >/dev/null 2>&1; then
    step "installing ${EXT_ID} with ${cli}"
    if "$cli" --install-extension "$VSIX" --force >/dev/null 2>&1; then
      pass "${EXT_ID} installed — reload the editor window (Ctrl+Shift+P: Developer: Reload Window)"
      return 0
    fi
    warn "${cli} could not install the extension"
  fi

  report_missing
  return 0
}

main
