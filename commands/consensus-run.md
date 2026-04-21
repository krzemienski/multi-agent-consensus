---
description: Run the full 3-agent consensus validation pipeline with unanimous gates.
argument-hint: "[--target PATH] [--phases P1,P2,P3] [--resume]"
allowed-tools: Read, Bash, Task, Glob, Grep
---

Activate the **consensus-pipeline** skill and run a full consensus validation pipeline against the target repository.

## Arguments

Parse `$ARGUMENTS`:

- `--target PATH` — path to target repo (default: `.`)
- `--phases P1,P2,...` — comma-separated phase list (default: from `$target/.claude/consensus.local.md` config, else `explore,audit,fix,verify`)
- `--resume` — continue from saved state at `$target/.consensus/state.json`

## Execution

Follow the consensus-pipeline skill's Pipeline Loop strictly. For each phase:

1. Announce the phase and gate number.
2. Run `bash ${CLAUDE_PLUGIN_ROOT}/skills/consensus-pipeline/scripts/init-evidence-dir.sh $TARGET $PHASE` to materialise the evidence tree.
3. Spawn Lead, Alpha, Bravo in a **single parallel tool-use block** using the Task tool with `subagent_type: lead|alpha|bravo`. All three Task calls MUST be emitted in one assistant turn — sequential spawns leak output across agents via the intermediate tool-result stream and break the independence guarantee (see `skills/consensus-pipeline/SKILL.md` Parallel Invocation Requirement).
4. Each subagent reads its phase prompt (interpolated from `references/phase-prompts.md`) and writes its vote JSON to `$TARGET/.consensus/evidence/$PHASE/$ROLE/gate-$N-vote.json`.
5. Run `bash ${CLAUDE_PLUGIN_ROOT}/skills/consensus-pipeline/scripts/gate-check.sh $TARGET $PHASE $N`:
   - Exit 0 → unanimous PASS → advance to next phase.
   - Exit 1 → enter fix cycle (up to `max_fix_cycles`, default 3).
6. On FAIL, aggregate findings from all three vote JSONs, surface to user (or invoke `fix_agent` if configured in `consensus.local.md`), then re-invoke ALL THREE agents with an incremented fix_cycle_count.

After every phase transition or fix cycle, write `$TARGET/.consensus/state.json` (including `schema_version: 1`) so `--resume` can recover cleanly.

On completion, invoke `/consensus-report` for final summary.

## Failure Modes

- **Malformed vote JSON** from any agent → `gate-check.sh` exits 2 (hard error). Halt pipeline, surface the malformed file path.
- **Max fix cycles exhausted** → write `state.json` with `status: failed`, halt.
- **User aborts** mid-run → state is preserved; `/consensus-run --resume` resumes from last complete phase.
