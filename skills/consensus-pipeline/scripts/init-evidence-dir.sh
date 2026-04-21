#!/usr/bin/env bash
set -euo pipefail
# Create per-phase, per-role evidence directory tree for a consensus run.
# Usage: init-evidence-dir.sh <target> <phase>

if [[ $# -ne 2 ]]; then
  echo "usage: init-evidence-dir.sh <target> <phase>" >&2
  exit 2
fi

target="$1"
phase="$2"

base="$target/.consensus/evidence/$phase"
for role in lead alpha bravo; do
  mkdir -p "$base/$role"
done

echo "$base"
