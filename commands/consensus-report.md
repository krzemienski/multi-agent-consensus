---
description: Generate a report from the last consensus pipeline run (reads state.json + evidence manifest).
argument-hint: "[--target PATH] [--format text|json]"
allowed-tools: Read, Bash, Glob
---

Port of `src/consensus/cli.py:150-184` (report subcommand) and `orchestrator.py:230-313` (print_report + generate_report_json). Reads `$target/.consensus/state.json` and the evidence manifest, renders a phase-by-phase summary. Read-only — never mutates state or evidence.

## Arguments

Parse `$ARGUMENTS`:

- `--target PATH` — target repo (default: `.`)
- `--format text|json` — output format (default: `text`)

## Execution

1. Resolve paths:
   - `STATE=$TARGET/.consensus/state.json`
   - `MANIFEST=$TARGET/.consensus/evidence/manifest.json`
2. If `STATE` absent, print `No pipeline state found at $STATE. Run /consensus-run first.` and exit non-zero.
3. If `--format json`:
   - Print the parsed state JSON merged with `evidence_manifest` (if `MANIFEST` exists), for example:
     `jq -s '.[0] + (if (.[1] // empty) then {evidence_manifest: .[1]} else {} end)' "$STATE" "$MANIFEST"` — or the state JSON alone if no manifest.
4. Else (`--format text`):
   - Render a table with columns: **phase**, **status**, **gates_run**, **fix_cycles**, **duration_s**.
   - For each phase, list the final vote roles + outcomes and the aggregated findings from any failing gates.
   - Summary footer: `gates_passed`, `total_fix_cycles`, `status` (`complete` | `in_progress` | `failed`).

The table schema matches `orchestrator.py:print_report`; the JSON shape matches `orchestrator.py:generate_report_json` so plugin and pipx CLI outputs are diffable.
