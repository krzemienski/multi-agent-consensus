#!/usr/bin/env bash
set -euo pipefail
# CLI fallback: invoke one consensus agent via `claude --print` subprocess and
# write its vote JSON to the canonical evidence path. Mirrors the semantics of
# src/consensus/gate.py:37-106 (run_agent_validation + parse_vote_response).
#
# Usage:
#   run-agent-cli.sh <role> <target> <phase> <gate_number> <model> \
#                    <system-prompt-path> <user-prompt>
#
# On success, prints the written vote file path to stdout and exits 0.
# Parse failures produce a FAIL vote (same fail-safe behaviour as gate.py:136-142).

if [[ $# -ne 7 ]]; then
  echo "usage: run-agent-cli.sh <role> <target> <phase> <gate_number> <model> <system-prompt-path> <user-prompt>" >&2
  exit 2
fi

role="$1"
target="$2"
phase="$3"
gate_number="$4"
model="$5"
system_prompt_path="$6"
user_prompt="$7"

if [[ ! -f "$system_prompt_path" ]]; then
  echo "system prompt file not found: $system_prompt_path" >&2
  exit 2
fi

base="$target/.consensus/evidence/$phase/$role"
mkdir -p "$base"
vote_file="$base/gate-${gate_number}-vote.json"

system_prompt="$(cat "$system_prompt_path")"

start="$(date +%s)"
set +e
raw="$(claude --print --model "$model" --system-prompt "$system_prompt" "$user_prompt" 2>&1)"
rc=$?
set -e
elapsed=$(( $(date +%s) - start ))

write_fail() {
  local reason="$1"
  jq -n \
    --arg role "$role" \
    --arg reason "$reason" \
    --argjson duration "$elapsed" \
    '{role:$role, outcome:"FAIL", reasoning:$reason, findings:[$reason], evidence_paths:[], duration_seconds:$duration, voted_at:(now|todateiso8601)}' \
    > "$vote_file"
  echo "$vote_file"
}

if [[ $rc -ne 0 ]]; then
  write_fail "Agent process failed (rc=$rc): $(printf '%s' "$raw" | head -c 200)"
  exit 0
fi

# Strip ```json / ``` fences per gate.py:123-129
clean="$(printf '%s' "$raw" \
  | sed -e 's/^[[:space:]]*//' \
  | sed -e 's/^```json//' -e 's/^```//' -e 's/```$//' \
  | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"

if ! printf '%s' "$clean" | jq empty >/dev/null 2>&1; then
  write_fail "Vote response parsing failed: agent returned non-JSON"
  exit 0
fi

# Normalize into the Vote shape. Accept either "evidence" (skill schema) or
# "evidence_paths" (models.py shape).
printf '%s' "$clean" | jq \
  --arg role "$role" \
  --argjson duration "$elapsed" \
  '{
    role: $role,
    outcome: ((.outcome // "FAIL") | ascii_upcase | (if . == "PASS" then "PASS" else "FAIL" end)),
    reasoning: (.reasoning // ""),
    findings: (.findings // []),
    evidence_paths: (.evidence_paths // .evidence // []),
    duration_seconds: $duration,
    voted_at: (now | todateiso8601)
  }' > "$vote_file"

echo "$vote_file"
