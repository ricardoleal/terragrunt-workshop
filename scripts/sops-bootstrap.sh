#!/usr/bin/env bash
# Encrypt the tour's secrets with sops + age — no cloud, no KMS.
#
# What it does:
#   1. makes sure an age key exists (one per machine, in ~/.config/sops/age)
#   2. writes data/secrets.yaml (plaintext, gitignored) if missing
#   3. encrypts it into data/secrets.enc.yaml — this file CAN live in git,
#      which is the whole point of sops
#   4. decrypts it back once, to prove the roundtrip works
#
# The private key never leaves your machine. Whoever holds the key can
# decrypt the file; anyone else sees ciphertext. No AWS account, no floci,
# no network: sops does the crypto locally with age.
#
# Idempotent: if data/secrets.enc.yaml already decrypts with your key it
# stops. If it does not (it was encrypted for someone else's key), it
# re-encrypts it for you. Re-run with FORCE=1 to rotate the values.
#
# Needs: openssl, sops and age-keygen. Missing sops and age are installed
# automatically from their pinned, checksum-verified releases — no apt, no
# sudo. On macOS you can also `brew install sops age`.
set -euo pipefail

# Tour files live in the repository root.
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DATA_DIR="${HERE}/data"
SECRETS_YAML="${DATA_DIR}/secrets.yaml"
SECRETS_ENC="${DATA_DIR}/secrets.enc.yaml"

# shellcheck source=scripts/lib.sh
. "${HERE}/scripts/lib.sh"

BIN_DIR="${HOME}/.local/bin"
SOPS_VERSION="3.13.3"
AGE_VERSION="1.3.2"

# Tools installed by an earlier run live here; make them visible without
# waiting for a new terminal to read PATH from the shell rc.
case ":${PATH}:" in
  *":${BIN_DIR}:"*) ;;
  *) export PATH="${BIN_DIR}:${PATH}" ;;
esac

# The sops CLI reads this file automatically. Terragrunt's
# sops_decrypt_file() does not: it only looks at the environment, which is
# why the tour asks you to export this path before applying.
export SOPS_AGE_KEY_FILE="${SOPS_AGE_KEY_FILE:-${HOME}/.config/sops/age/keys.txt}"

step() { printf '  ..   %s\n' "$1"; }
pass() { printf '  ok   %s\n' "$1"; }
die()  { printf 'sops-bootstrap: %s\n' "$*" >&2; exit 1; }

# Install sops from its pinned release. No apt: the package lags and the
# install needs sudo, which a workshop VM should not ask for.
ensure_sops() {
  command -v sops >/dev/null 2>&1 && return 0

  local os arch asset base tmp
  os="$(detect_os)" || die "unsupported OS for the sops download"
  arch="$(detect_arch)" || die "unsupported architecture for the sops download"
  asset="sops-v${SOPS_VERSION}.${os}.${arch}"
  base="https://github.com/getsops/sops/releases/download/v${SOPS_VERSION}"
  tmp="$(mktemp -d)"

  step "downloading sops ${SOPS_VERSION} (${os}/${arch}, ~50 MB, one time)"
  download "${base}/sops-v${SOPS_VERSION}.checksums.txt" "${tmp}/checksums.txt" ||
    { rm -rf "${tmp}"; die "could not download the sops checksums — is outbound HTTPS to github.com allowed?"; }
  download "${base}/${asset}" "${tmp}/${asset}" ||
    { rm -rf "${tmp}"; die "could not download ${asset}"; }
  verify_checksum "${tmp}/checksums.txt" "${asset}" "${tmp}/${asset}" ||
    { rm -rf "${tmp}"; die "sops download failed checksum verification"; }

  mkdir -p "${BIN_DIR}"
  install -m 0755 "${tmp}/${asset}" "${BIN_DIR}/sops"
  rm -rf "${tmp}"
  export PATH="${BIN_DIR}:${PATH}"
  pass "installed sops ${SOPS_VERSION} in ${BIN_DIR}"
}

# age publishes per-OS/arch archives named like age-v1.3.2-linux-amd64.tar.gz.
age_label() {
  case "$1/$2" in
    linux/amd64) printf 'linux-amd64\n' ;;
    linux/arm64) printf 'linux-arm64\n' ;;
    darwin/amd64) printf 'darwin-amd64\n' ;;
    darwin/arm64) printf 'darwin-arm64\n' ;;
    *) return 1 ;;
  esac
}

# SHA-256 of those archives for the pinned AGE_VERSION.
age_sha256() {
  case "$1" in
    linux-amd64) printf '%s\n' "cbe24006683f8eb669266162894b9a522a1af52f2665fbc63a4bb032ed26ac10" ;;
    linux-arm64) printf '%s\n' "6b8dc4333c53a5a57c9e5834e3a48f92605d7154014cd07269ff3327db5d37f4" ;;
    darwin-amd64) printf '%s\n' "1d1e4bc66e1427edad7739ae7616157de0e79db8b6d2a1497d7d9925fb06a539" ;;
    darwin-arm64) printf '%s\n' "e2020b073c44f692685a24d6abc378817eb81ffaaf49fd0531ef8565f767f2f5" ;;
    *) return 1 ;;
  esac
}

# age-keygen is only needed once, to create the key. Installed from the same
# pinned release as sops, for the same reason: no apt, no sudo.
ensure_age_keygen() {
  command -v age-keygen >/dev/null 2>&1 && return 0

  local os arch label asset base tmp
  os="$(detect_os)" || die "unsupported OS for the age download"
  arch="$(detect_arch)" || die "unsupported architecture for the age download"
  if ! label="$(age_label "${os}" "${arch}")"; then
    die "age has no build for ${os}/${arch}; install age-keygen by hand"
  fi
  asset="age-v${AGE_VERSION}-${label}.tar.gz"
  base="https://github.com/FiloSottile/age/releases/download/v${AGE_VERSION}"
  tmp="$(mktemp -d)"

  step "downloading age ${AGE_VERSION} (${os}/${arch}, ~19 MB, one time)"
  download "${base}/${asset}" "${tmp}/${asset}" ||
    { rm -rf "${tmp}"; die "could not download ${asset} — is outbound HTTPS to github.com allowed?"; }
  if [ "$(sha256_of "${tmp}/${asset}")" != "$(age_sha256 "${label}")" ]; then
    rm -rf "${tmp}"
    die "age download failed checksum verification"
  fi

  tar -xzf "${tmp}/${asset}" -C "${tmp}"
  mkdir -p "${BIN_DIR}"
  install -m 0755 "${tmp}/age/age-keygen" "${BIN_DIR}/age-keygen"
  install -m 0755 "${tmp}/age/age" "${BIN_DIR}/age"
  rm -rf "${tmp}"
  export PATH="${BIN_DIR}:${PATH}"
  pass "installed age ${AGE_VERSION} (age, age-keygen) in ${BIN_DIR}"
}

ensure_sops
command -v openssl >/dev/null 2>&1 ||
  die "'openssl' is not on PATH (install openssl, then re-run)"

# The recipient (public key) is what sops encrypts to. It can be read from
# the key file itself, so a machine that already has a key does not need
# age-keygen just to run the tour.
recipient() {
  if command -v age-keygen >/dev/null 2>&1; then
    age-keygen -y "${SOPS_AGE_KEY_FILE}"
  else
    sed -n 's/^# public key: //p' "${SOPS_AGE_KEY_FILE}" | head -1
  fi
}

step "checking the age key (${SOPS_AGE_KEY_FILE})"
if [ ! -f "${SOPS_AGE_KEY_FILE}" ]; then
  ensure_age_keygen
  mkdir -p "$(dirname "${SOPS_AGE_KEY_FILE}")"
  chmod 700 "$(dirname "${SOPS_AGE_KEY_FILE}")"
  age-keygen -o "${SOPS_AGE_KEY_FILE}" 2>/dev/null
  chmod 600 "${SOPS_AGE_KEY_FILE}"
  pass "generated a new age key"
else
  pass "using the existing age key"
fi

RECIPIENT="$(recipient)"
[ -n "${RECIPIENT}" ] || die "could not read a public key from ${SOPS_AGE_KEY_FILE}"
pass "recipient: ${RECIPIENT}"

step "writing the plaintext secrets file (data/secrets.yaml, gitignored)"
if [ ! -f "${SECRETS_YAML}" ]; then
  cat > "${SECRETS_YAML}" <<EOF
# Plaintext source of the tour secrets. Never commit this file.
db_password: "$(openssl rand -hex 12)"
api_token:   "$(openssl rand -hex 8)"
EOF
  pass "wrote data/secrets.yaml"
else
  pass "data/secrets.yaml already exists (FORCE=1 to regenerate)"
fi

# Already encrypted for this key? Nothing to do.
if [ -f "${SECRETS_ENC}" ] && [ "${FORCE:-0}" != "1" ] &&
  sops --decrypt "${SECRETS_ENC}" >/dev/null 2>&1; then
  pass "data/secrets.enc.yaml already decrypts with this key — nothing to do"
  printf '\nDone. Now run the tour:\n'
  printf '  export SOPS_AGE_KEY_FILE=%s\n' "${SOPS_AGE_KEY_FILE}"
  printf '  cd dev/tour && terragrunt run apply && terragrunt output values\n'
  exit 0
fi

step "encrypting with sops (age recipient only)"
tmp="$(mktemp)"
trap 'rm -f "${tmp}"' EXIT
sops --encrypt --age "${RECIPIENT}" "${SECRETS_YAML}" > "${tmp}"
mv "${tmp}" "${SECRETS_ENC}"
trap - EXIT
pass "wrote data/secrets.enc.yaml — safe to commit"

step "decrypting once to prove the roundtrip works"
sops --decrypt "${SECRETS_ENC}" | grep -q "db_password" ||
  die "decryption failed"
pass "sops_decrypt_file() will find db_password and api_token in the tour"

echo ""
echo "Done. Terragrunt needs the key path in its environment, so export it"
echo "in this shell before running the tour (new terminals need it again):"
echo ""
echo "  export SOPS_AGE_KEY_FILE=${SOPS_AGE_KEY_FILE}"
echo "  cd dev/tour && terragrunt run apply && terragrunt output values"
