#!/usr/bin/env bash
set -euo pipefail
# Read three per-role vote JSONs and emit a merged gate-N-verdict.json
# matching the models.py:GateResult shape (see references/evidence-schema.md).
# Usage: merge-votes.sh <target> <phase> <gate_number>

if [[ $# -ne 3 ]]; then
  echo "usage: merge-votes.sh <target> <phase> <gate_number>" >&2
  exit 2
fi

target="$1"
phase="$2"
gate_number="$3"

base="$target/.consensus/evidence/$phase"
out="$base/gate-${gate_number}-verdict.json"

# Guarantee all three vote files exist and parse before we touch the verdict.
missing=()
for role in lead alpha bravo; do
  vote_file="$base/$role/gate-${gate_number}-vote.json"
  if [[ ! -f "$vote_file" ]]; then
    missing+=("$vote_file")
    continue
  fi
  if ! jq empty "$vote_file" >/dev/null 2>&1; then
    echo "malformed JSON in vote file: $vote_file" >&2
    exit 2
  fi
done

if (( ${#missing[@]} > 0 )); then
  {
    echo "missing vote files:"
    printf '  %s\n' "${missing[@]}"
  } >&2
  exit 2
fi

jq -n \
  --arg phase "$phase" \
  --argjson gate_number "$gate_number" \
  --slurpfile lead  "${base}/lead/gate-${gate_number}-vote.json" \
  --slurpfile alpha "${base}/alpha/gate-${gate_number}-vote.json" \
  --slurpfile bravo "${base}/bravo/gate-${gate_number}-vote.json" \
  '
    ($lead[0]) as $l | ($alpha[0]) as $a | ($bravo[0]) as $b |
    ([ $l, $a, $b ]) as $votes |
    {
      schema_version: 1,
      phase_name: $phase,
      gate_number: $gate_number,
      votes: $votes,
      unanimous_pass: ($votes | map(.outcome == "PASS") | all),
      evidence: [],
      fix_cycle_count: ($votes | map(.fix_cycle_count // 0) | max // 0),
      checked_at: (now | todateiso8601),
      failing_roles: ($votes | map(select(.outcome != "PASS")) | map(.role)),
      findings: ($votes | map(select(.outcome != "PASS") | (.findings // [])) | add // [])
    }
  ' > "$out"

echo "$out"
