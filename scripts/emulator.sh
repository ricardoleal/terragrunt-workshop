#!/usr/bin/env bash
# Manage the local AWS emulator used by chapter 6.
#
# fakecloud implements the S3 API on http://127.0.0.1:4566. s5cmd is the tiny
# S3 client used to create the bucket and show the state objects. Both are
# pinned, checksum-verified and installed into ~/.local/bin. Neither needs
# Docker, an AWS account, or any real credentials.
#
# State is kept outside the repository, in
# ~/.local/share/terragrunt-workshop/fakecloud, so `make clean` can never
# delete the remote state you are inspecting.
set -euo pipefail

# shellcheck source=scripts/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# Pin the emulator toolchain here. Bump both versions together and re-run
# `make emulator` (see the note in docs/platforms.md).
FAKECLOUD_VERSION="v0.51.0"
S5CMD_VERSION="2.3.0"

PORT="${TGW_EMULATOR_PORT:-4566}"
BUCKET="${TGW_STATE_BUCKET:-tg-state}"
BIN_DIR="${HOME}/.local/bin"
EMU_HOME="${TGW_EMULATOR_HOME:-${XDG_DATA_HOME:-$HOME/.local/share}/terragrunt-workshop/fakecloud}"
DATA_DIR="${EMU_HOME}/data"
LOG_FILE="${EMU_HOME}/fakecloud.log"
PID_FILE="${EMU_HOME}/fakecloud.pid"
ENDPOINT="http://127.0.0.1:${PORT}"

export PATH="${BIN_DIR}:${PATH}"

# The S3 block in live/root.hcl uses these literal credentials. fakecloud
# does not validate them unless it is started with --verify-sigv4.
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_REGION=us-east-1
export AWS_DEFAULT_REGION=us-east-1

TMP_DIR=""

cleanup() {
  if [ -n "${TMP_DIR}" ]; then
    rm -rf "${TMP_DIR}"
  fi
}
trap cleanup EXIT

step() { printf '  ..   %s\n' "$1"; }
pass() { printf '  ok   %s\n' "$1"; }
warn() { printf '  !!   %s\n' "$1"; }
die() {
  printf 'emulator: %s\n' "$*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
usage: emulator.sh up|down|status|ls

  up      install fakecloud and s5cmd if needed, start the emulator, and
          create the state bucket
  down    stop the emulator (S3 state stays on disk for the next start)
  status  show whether the emulator is running and how many objects exist
  ls      list the objects in the state bucket

Environment overrides: TGW_EMULATOR_PORT, TGW_STATE_BUCKET,
TGW_EMULATOR_HOME.
EOF
}

fakecloud_installed() {
  [ -x "${BIN_DIR}/fakecloud" ] &&
    "${BIN_DIR}/fakecloud" --version 2>/dev/null | grep -q "${FAKECLOUD_VERSION#v}"
}

s5cmd_installed() {
  [ -x "${BIN_DIR}/s5cmd" ] &&
    "${BIN_DIR}/s5cmd" version 2>/dev/null | grep -q "v${S5CMD_VERSION}"
}

fakecloud_asset() {
  local os arch
  os="$(detect_os)" || die "unsupported operating system: $(uname -s)"
  arch="$(detect_arch)" || die "unsupported architecture: $(uname -m)"
  printf 'fakecloud-%s-%s-%s.tar.gz\n' "${FAKECLOUD_VERSION}" "${os}" "${arch}"
}

s5cmd_asset() {
  local os arch label
  os="$(detect_os)" || die "unsupported operating system: $(uname -s)"
  arch="$(detect_arch)" || die "unsupported architecture: $(uname -m)"
  case "${os}/${arch}" in
    darwin/amd64) label="macOS-64bit" ;;
    darwin/arm64) label="macOS-arm64" ;;
    linux/amd64) label="Linux-64bit" ;;
    linux/arm64) label="Linux-arm64" ;;
    *) die "no s5cmd build for ${os}/${arch}" ;;
  esac
  printf 's5cmd_%s_%s.tar.gz\n' "${S5CMD_VERSION}" "${label}"
}

install_fakecloud() {
  local asset url label
  if fakecloud_installed; then
    pass "fakecloud ${FAKECLOUD_VERSION} already installed"
    return 0
  fi

  asset="$(fakecloud_asset)"
  url="https://github.com/faiscadev/fakecloud/releases/download/${FAKECLOUD_VERSION}/${asset}"
  label="fakecloud-${FAKECLOUD_VERSION}-$(detect_os)-$(detect_arch)"

  TMP_DIR="$(mktemp -d)"
  step "downloading ${asset} (~70 MB, one time)"
  download "${url}" "${TMP_DIR}/${asset}"
  download "${url}.sha256" "${TMP_DIR}/${asset}.sha256"
  verify_checksum "${TMP_DIR}/${asset}.sha256" "${asset}" "${TMP_DIR}/${asset}"
  tar -xzf "${TMP_DIR}/${asset}" -C "${TMP_DIR}"
  install -m 0755 "${TMP_DIR}/${label}/fakecloud" "${BIN_DIR}/fakecloud"
  rm -rf "${TMP_DIR}"
  TMP_DIR=""
  pass "installed fakecloud ${FAKECLOUD_VERSION}"
}

install_s5cmd() {
  local asset url sums
  if s5cmd_installed; then
    pass "s5cmd ${S5CMD_VERSION} already installed"
    return 0
  fi

  asset="$(s5cmd_asset)"
  url="https://github.com/peak/s5cmd/releases/download/v${S5CMD_VERSION}/${asset}"

  TMP_DIR="$(mktemp -d)"
  step "downloading s5cmd ${S5CMD_VERSION} (~5 MB, one time)"
  download "${url}" "${TMP_DIR}/${asset}"
  download "https://github.com/peak/s5cmd/releases/download/v${S5CMD_VERSION}/s5cmd_checksums.txt" \
    "${TMP_DIR}/s5cmd_checksums.txt"
  verify_checksum "${TMP_DIR}/s5cmd_checksums.txt" "${asset}" "${TMP_DIR}/${asset}"
  tar -xzf "${TMP_DIR}/${asset}" -C "${TMP_DIR}"
  install -m 0755 "${TMP_DIR}/s5cmd" "${BIN_DIR}/s5cmd"
  rm -rf "${TMP_DIR}"
  TMP_DIR=""
  pass "installed s5cmd ${S5CMD_VERSION}"
}

serve_healthy() {
  [ -x "${BIN_DIR}/fakecloud" ] &&
    "${BIN_DIR}/fakecloud" --addr "127.0.0.1:${PORT}" healthcheck >/dev/null 2>&1
}

serve_running() {
  [ -f "${PID_FILE}" ] && kill -0 "$(cat "${PID_FILE}")" 2>/dev/null
}

s3() {
  "${BIN_DIR}/s5cmd" --endpoint-url "${ENDPOINT}" "$@"
}

start_emulator() {
  local i
  if serve_healthy; then
    pass "fakecloud already listening on ${ENDPOINT}"
    return 0
  fi

  if serve_running; then
    step "waiting for fakecloud on ${ENDPOINT}"
  else
    mkdir -p "${EMU_HOME}" "${DATA_DIR}"
    step "starting fakecloud on ${ENDPOINT}"
    : >"${LOG_FILE}"
    nohup "${BIN_DIR}/fakecloud" \
      --addr "127.0.0.1:${PORT}" \
      --storage-mode persistent \
      --data-path "${DATA_DIR}" \
      >>"${LOG_FILE}" 2>&1 &
    echo $! >"${PID_FILE}"
  fi

  i=0
  while [ "${i}" -lt 100 ]; do
    if serve_healthy; then
      pass "fakecloud ${FAKECLOUD_VERSION} listening on ${ENDPOINT}"
      return 0
    fi
    if ! serve_running; then
      printf '\n' >&2
      tail -20 "${LOG_FILE}" >&2 || true
      die "fakecloud exited during startup; full log: ${LOG_FILE}"
    fi
    sleep 0.1
    i=$((i + 1))
  done

  tail -20 "${LOG_FILE}" >&2 || true
  die "fakecloud did not become healthy within 10 seconds"
}

ensure_bucket() {
  if s3 ls "s3://${BUCKET}" >/dev/null 2>&1; then
    pass "bucket s3://${BUCKET} ready"
    return 0
  fi

  step "creating bucket s3://${BUCKET}"
  s3 mb "s3://${BUCKET}" >/dev/null
  pass "bucket s3://${BUCKET} ready"
}

cmd_up() {
  mkdir -p "${BIN_DIR}"
  install_fakecloud
  install_s5cmd
  start_emulator
  ensure_bucket
  printf '\n'
  printf 'Emulator ready: %s, bucket s3://%s.\n' "${ENDPOINT}" "${BUCKET}"
  printf 'Next: chapter 6 (docs/06-backends.md).\n'
}

cmd_down() {
  local pid i
  if serve_running; then
    pid="$(cat "${PID_FILE}")"
    step "stopping fakecloud (pid ${pid})"
    kill "${pid}" 2>/dev/null || true
    i=0
    while kill -0 "${pid}" 2>/dev/null && [ "${i}" -lt 50 ]; do
      sleep 0.1
      i=$((i + 1))
    done
    if kill -0 "${pid}" 2>/dev/null; then
      kill -9 "${pid}" 2>/dev/null || true
    fi
    pass "stopped"
  elif serve_healthy; then
    warn "something is listening on ${ENDPOINT} but was not started by this script"
    warn "stop it with: pkill -f 'fakecloud --addr 127.0.0.1:${PORT}'"
  else
    pass "not running"
  fi

  rm -f "${PID_FILE}"
  printf 'State is kept in %s; the next "make emulator" reuses it.\n' "${DATA_DIR}"
}

cmd_status() {
  if serve_healthy; then
    printf 'emulator: running at %s (fakecloud %s)\n' "${ENDPOINT}" "${FAKECLOUD_VERSION}"
    if s3 ls "s3://${BUCKET}" >/dev/null 2>&1; then
      local count
      count="$(s3 ls "s3://${BUCKET}/*" 2>/dev/null | wc -l | tr -d ' ')"
      printf 'bucket:   s3://%s (%s objects)\n' "${BUCKET}" "${count}"
    else
      printf 'bucket:   s3://%s (missing; run make emulator)\n' "${BUCKET}"
    fi
  else
    printf 'emulator: not running (run make emulator)\n'
  fi
  printf 'data:     %s\n' "${DATA_DIR}"
}

cmd_ls() {
  local out
  if ! serve_healthy; then
    die "the emulator is not running; run: make emulator"
  fi
  if ! s3 ls "s3://${BUCKET}" >/dev/null 2>&1; then
    die "bucket s3://${BUCKET} does not exist; run: make emulator"
  fi

  out="$(s3 ls "s3://${BUCKET}/*" 2>/dev/null || true)"
  if [ -z "${out}" ]; then
    printf 's3://%s is empty.\n' "${BUCKET}"
  else
    printf '%s\n' "${out}"
  fi
}

case "${1:-}" in
  up) cmd_up ;;
  down) cmd_down ;;
  status) cmd_status ;;
  ls) cmd_ls ;;
  help | -h | --help) usage ;;
  *)
    usage >&2
    exit 1
    ;;
esac
