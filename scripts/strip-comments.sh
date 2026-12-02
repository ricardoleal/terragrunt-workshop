#!/usr/bin/env bash
# Print a file with full-line and trailing '#' comments removed.
# Lives here because Cloud Shell tutorials refuse to auto-populate
# command blocks containing characters such as '#'.
set -euo pipefail

if [ "$#" -ne 1 ]; then
  echo "usage: $0 FILE" >&2
  exit 2
fi

sed -E 's/(^|[[:space:]])#.*$//' "$1"
