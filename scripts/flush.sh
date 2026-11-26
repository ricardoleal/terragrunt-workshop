#!/usr/bin/env bash
# Free disk space taken by regenerable workshop artifacts. Useful on
# Google Cloud Shell, where the persistent disk is small and Docker images
# land on it too (/var/lib/docker lives on the same device as $HOME).
#
#   scripts/flush.sh            remove every .terragrunt-cache/ and
#                               .terraform/ directory in this repository
#   scripts/flush.sh --docker   also stop Floci, remove its images and
#                               prune dangling Docker data
#
# Never touched:
#   * state files (*.tfstate) next to each unit and under .state/ — your
#     resources survive;
#   * Floci's data directory (~/.local/share/terragrunt-workshop/floci);
#   * the shared provider plugin cache (~/.terraform.d/plugin-cache), which
#     is what keeps re-initialising cheap after a flush.
#
# Everything removed here is re-created by the next terragrunt run or
# `make floci-start`. Safe to run between any two parts of the workshop.
set -euo pipefail

# shellcheck source=scripts/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

DOCKER=0
case "${1:-}" in
  --docker) DOCKER=1 ;;
  "") ;;
  *)
    echo "usage: scripts/flush.sh [--docker]" >&2
    exit 2
    ;;
esac

step() { printf '  ..   %s\n' "$1"; }
pass() { printf '  ok   %s\n' "$1"; }
warn() { printf '  !!   %s\n' "$1"; }

human_kb() {
  awk -v kb="$1" 'BEGIN {
    if (kb >= 1048576) printf "%.1f GB", kb / 1048576
    else if (kb >= 1024) printf "%.1f MB", kb / 1024
    else printf "%d KB", kb
  }'
}

TOTAL_KB=0

# remove_dirs <directory-name>: delete every directory with that name in the
# repository and add its size to the running total. -prune keeps find out of
# the directories it is about to delete.
remove_dirs() {
  local name="$1" dir size count=0 freed=0
  while IFS= read -r -d '' dir; do
    size="$(du -sk "$dir" 2>/dev/null | awk '{print $1}')"
    freed=$((freed + ${size:-0}))
    count=$((count + 1))
    rm -rf "$dir"
  done < <(find "$TGW_REPO_ROOT" -type d -name "$name" -prune -print0)

  TOTAL_KB=$((TOTAL_KB + freed))
  if [ "$count" -gt 0 ]; then
    pass "removed ${count} ${name}/ director$([ "$count" -eq 1 ] && echo y || echo ies) ($(human_kb "$freed"))"
  else
    pass "no ${name}/ directories found"
  fi
}

flush_docker() {
  if ! command -v docker >/dev/null 2>&1 || ! docker info >/dev/null 2>&1; then
    warn "Docker is not available; skipping the Docker cleanup"
    return
  fi

  step "stopping Floci and removing its containers"
  docker compose --project-name terragrunt-workshop-floci \
    -f "${TGW_REPO_ROOT}/floci.compose.yml" down --remove-orphans >/dev/null 2>&1 || true

  local images
  images="$(docker images --filter 'reference=floci/*' -q | sort -u)"
  if [ -n "$images" ]; then
    step "removing the Floci images (re-downloaded by the next make floci-start)"
    # shellcheck disable=SC2086
    docker rmi -f $images >/dev/null
  fi

  step "pruning dangling Docker data"
  docker system prune -f >/dev/null

  pass "Docker cleanup done; docker system df:"
  docker system df | sed 's/^/       /'
}

printf '\nFlushing regenerable workshop artifacts...\n\n'

remove_dirs ".terragrunt-cache"
remove_dirs ".terraform"

if [ "$DOCKER" -eq 1 ]; then
  flush_docker
fi

printf '\n  freed about %s from %s\n' "$(human_kb "$TOTAL_KB")" "$TGW_REPO_ROOT"
printf '  state files were not touched; the next terragrunt run re-creates the caches.\n\n'
df -h "$TGW_REPO_ROOT" | sed 's/^/  /'
printf '\n'
