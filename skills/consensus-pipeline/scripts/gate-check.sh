#!/usr/bin/env bash
set -euo pipefail
# Consensus gate check — dual-mode.
#
# Authoritative mode (invoked by skill step 5):
#   gate-check.sh <target> <phase> <gate_number>
#   Reads per-role vote JSONs at
#     $target/.consensus/evidence/$phase/{lead,alpha,bravo}/gate-<N>-vote.json
#   Writes merged gate-<N>-verdict.json, exits 0 on unanimous PASS else 1.
#   Exit 2 on hard error (missing/malformed input).
#
# Advisory mode (invoked by SubagentStop hook):
#   gate-check.sh --advisory
#   Silent exit 0 unless a consensus pipeline is active in CWD and the latest
#   verdict shows unanimous_pass=false. In that case, prints a systemMessage
#   JSON to stdout reminding the parent agent that a fix cycle is expected.

# Resolve plugin root. CC injects CLAUDE_PLUGIN_ROOT when the hook or skill
# invokes this script; the fallback is useful for local testing.
PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)}"

advisory_mode() {
  local target="${PWD}"
  local config="$target/.claude/consensus.local.md"
  local state="$target/.consensus/state.json"

  # Plugin not in use here → silent exit
  [[ -f "$config" ]] || exit 0
  [[ -f "$state" ]] || exit 0
  command -v jq >/dev/null 2>&1 || exit 0

  local phase
  phase="$(jq -r '.phases[.current_phase_index].name // empty' "$state" 2>/dev/null || true)"
  [[ -n "$phase" ]] || exit 0

  local dir="$target/.consensus/evidence/$phase"
  [[ -d "$dir" ]] || exit 0

  local latest
  latest="$(ls -1 "$dir"/gate-*-verdict.json 2>/dev/null | sort -V | tail -n 1 || true)"
  [[ -n "$latest" ]] || exit 0

  local unanimous
  unanimous="$(jq -r '.unanimous_pass' "$latest" 2>/dev/null || echo "null")"
  if [[ "$unanimous" == "false" ]]; then
    jq -n --arg phase "$phase" --arg verdict "$latest" \
      '{systemMessage: ("Consensus gate CLOSED for phase \"" + $phase + "\". See " + $verdict + ". A fix cycle is expected before phase advancement.")}'
  fi
  exit 0
}

if [[ "${1:-}" == "--advisory" ]]; then
  advisory_mode
fi

# ---- Authoritative mode ------------------------------------------------------

if [[ $# -ne 3 ]]; then
  echo "usage: gate-check.sh <target> <phase> <gate_number> | --advisory" >&2
  exit 2
fi

target="$1"
phase="$2"
gate_number="$3"

base="$target/.consensus/evidence/$phase"

for role in lead alpha bravo; do
  vote_file="$base/$role/gate-${gate_number}-vote.json"
  if [[ ! -f "$vote_file" ]]; then
    echo "missing vote file: $vote_file" >&2
    exit 2
  fi
  if ! jq empty "$vote_file" >/dev/null 2>&1; then
    echo "malformed JSON: $vote_file" >&2
    exit 2
  fi
done

merge_script="$PLUGIN_ROOT/skills/consensus-pipeline/scripts/merge-votes.sh"
if [[ ! -x "$merge_script" ]]; then
  # Fallback — in case the hook/skill was invoked outside the plugin tree.
  merge_script="$(dirname "${BASH_SOURCE[0]}")/merge-votes.sh"
fi

"$merge_script" "$target" "$phase" "$gate_number" >/dev/null

verdict="$base/gate-${gate_number}-verdict.json"
unanimous="$(jq -r '.unanimous_pass' "$verdict")"

summary="$(jq -r '
  if (.failing_roles | length) == 0
  then "UNANIMOUS PASS"
  else "FAILED — failing roles: " + (.failing_roles | join(","))
  end
' "$verdict")"
echo "Gate #${gate_number} (${phase}): ${summary}"

if [[ "$unanimous" == "true" ]]; then
  exit 0
fi
exit 1
