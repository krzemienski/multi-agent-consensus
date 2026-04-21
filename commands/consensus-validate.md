---
description: Run a single consensus gate check for one phase (no pipeline state advancement).
argument-hint: "--phase PHASE [--target PATH]"
allowed-tools: Read, Bash, Task, Glob, Grep
---

Activate the **consensus-pipeline** skill for a single-phase gate check. Unlike `/consensus-run`, this produces evidence but does NOT mutate `$target/.consensus/state.json` — useful for spot-checks after a targeted fix. Ports `src/consensus/cli.py:101-147` (validate subcommand) semantics.

## Arguments

Parse `$ARGUMENTS`:

- `--phase PHASE` (required) — the phase to validate (e.g., `audit`)
- `--target PATH` — path to target repo (default: `.`)

## Execution

1. Read config from `$TARGET/.claude/consensus.local.md` (fall back to defaults from `src/consensus/config.py:29-56`).
2. Verify `PHASE` is a known phase name per config + defaults. Exit non-zero if unknown.
3. Run `bash ${CLAUDE_PLUGIN_ROOT}/skills/consensus-pipeline/scripts/init-evidence-dir.sh $TARGET $PHASE`.
4. Spawn Lead, Alpha, Bravo in one parallel tool-use block via the Task tool (same independence rules as `/consensus-run`).
5. Run `bash ${CLAUDE_PLUGIN_ROOT}/skills/consensus-pipeline/scripts/gate-check.sh $TARGET $PHASE 1` (single gate, gate_number=1).
6. Print the verdict from `$TARGET/.consensus/evidence/$PHASE/gate-1-verdict.json`. Do NOT create or modify `$TARGET/.consensus/state.json` — this command is a spot-check, not a pipeline run.

Exit 0 on unanimous PASS, 1 on any FAIL, 2 on hard error (malformed JSON / missing votes).
