# Gate Evaluation — Unanimity Math and Fix-Cycle Rules

This reference documents the gate-evaluation semantics that `gate-check.sh` and the
skill's step-5 logic must implement. It ports `src/consensus/gate.py` into plain
prose so that a bash script author or a skill executor can reproduce the exact
Python CLI behavior without reading the Python source.

## The Unanimity Rule

A gate opens if and only if all three agents (Lead, Alpha, Bravo) voted PASS. Any
single FAIL keeps the gate closed.

Formal rule:

```
unanimous_pass := (lead.outcome == "PASS")
              AND (alpha.outcome == "PASS")
              AND (bravo.outcome == "PASS")
```

Ports `models.py:GateResult.from_votes` at line 154:
`unanimous = all(v.is_pass() for v in votes)`.

There is no 2-of-3 threshold. There is no tie-breaking by Lead. Unanimity is the
only threshold by design — the consensus pattern's value proposition is that each
role catches what the others miss, so a FAIL from any role is authoritative.

## Edge Cases

### Missing vote JSON

If any of the three vote files does not exist after the three Task calls return,
treat it as a hard parse error: exit code 2 from `gate-check.sh`. Do not pretend
a missing vote is PASS. Do not pretend it is FAIL. This is a gate-infrastructure
problem (the subagent did not write its vote) and must be surfaced to the user.

Ports `gate.py:77-84` behavior for `FileNotFoundError` — the Python CLI treats this
as FAIL with the reasoning "Claude CLI not found — cannot validate". The plugin
makes it exit-2 because the failure mode is broader than "claude CLI missing".

### Malformed JSON

If a vote file exists but its contents do not parse as JSON, default to FAIL for
that agent with the reasoning "Vote response parsing failed". Ports `gate.py:136-142`:

```python
except json.JSONDecodeError as e:
    return Vote(
        role=role,
        outcome=VoteOutcome.FAIL,
        reasoning=f"Vote response parsing failed: {e}",
        findings=["Agent response was not valid JSON — treating as FAIL for safety"],
        duration_seconds=duration,
    )
```

Rationale: silent failure would allow a buggy agent to "PASS" every gate by
returning garbage. Defaulting to FAIL forces the gate closed and surfaces the
parse problem to the user via findings.

### Timeout

If an agent does not return within `timeout_seconds` (default 300s), treat as FAIL
with the reasoning "Validation timed out after Ns". Ports `gate.py:85-93`.
`scripts/gate-check.sh` does not implement the timeout itself — the Task tool
handles its own timeout. The script only reads the three vote files after the
parent skill has waited for all three Tasks to return.

### Zero findings on a FAIL

A vote may be `outcome: FAIL` with an empty `findings: []` array. This is valid —
it means the agent is uncertain but chose to FAIL for safety rather than wave
through. The unanimity rule still applies: the gate closes. `all_findings()`
returns an empty list from this agent; other failing agents' findings still surface.

Ports `models.py:168-174`:

```python
def all_findings(self) -> list[str]:
    findings: list[str] = []
    for vote in self.votes:
        if vote.is_fail():
            findings.extend(vote.findings)
    return findings
```

## The Fix Cycle

When a gate fails and `fix_cycle_count < max_fix_cycles`:

1. Collect all findings across failing agents (concat of their `findings` arrays).
2. Surface the findings to the user or to a configured `fix_agent`.
3. Wait for a fix signal — the user responds with "applied" or "proceed", or the
   fix agent returns completion.
4. Re-invoke ALL THREE agents with `fix_cycle_count + 1`. This is the critical
   property: all three re-validate, not just the one that failed.

Ports `orchestrator.py:177-183` and `gate.py:277-338`.

### Why all three re-validate

A fix applied to address Alpha's finding may have broken something Bravo already
validated. The only way to know is to re-validate with all three roles. Re-running
only the failing agent is a tempting efficiency, but it destroys the consensus
invariant: the gate now reflects "Alpha is happy after the fix", not "all three
roles still agree after the fix".

Sequence of a typical fix cycle on the audit phase:

```
gate-1: lead=PASS, alpha=FAIL, bravo=PASS         → unanimous_pass=false, fix_cycle=0
user applies fix for alpha's findings
gate-2: lead=PASS, alpha=PASS, bravo=PASS         → unanimous_pass=true,  fix_cycle=1 → advance
```

Counter-example where the fix regressed:

```
gate-1: lead=PASS, alpha=FAIL, bravo=PASS         → unanimous_pass=false, fix_cycle=0
user applies fix for alpha's findings
gate-2: lead=FAIL, alpha=PASS, bravo=PASS         → unanimous_pass=false, fix_cycle=1
(the fix Alpha demanded broke Lead's architectural invariant — caught by re-run)
```

### Max fix cycles

Default `max_fix_cycles=3` (`config.py:37`). After three failed fix cycles, the
phase is marked FAILED and the pipeline halts. Ports `orchestrator.py:166-174`.

Do NOT raise the cap unless you are certain the gate failure is a noisy agent
rather than a real defect. Raising the cap hides genuine gate failures behind
fix-loop fatigue.

## gate-check.sh Modes

The script is dual-mode.

### Authoritative mode

Invoked by the skill at step 5.

```
bash gate-check.sh <target_path> <phase_name> <gate_number>
```

Behavior:

1. Read three vote JSONs: `$target/.consensus/evidence/$phase/{lead,alpha,bravo}/gate-$N-vote.json`.
2. If any file is missing or malformed JSON, print an error to stderr and exit 2.
3. Compute `unanimous = (lead.outcome == "PASS") && (alpha.outcome == "PASS") && (bravo.outcome == "PASS")`.
4. Write `$target/.consensus/evidence/$phase/gate-$N-verdict.json` with the shape
   from `references/evidence-schema.md` GateResult.
5. Exit 0 on unanimous; exit 1 otherwise.

### Advisory mode

Invoked by the SubagentStop hook.

```
bash gate-check.sh --advisory
```

Behavior:

1. Check for `.claude/consensus.local.md` in the current working directory. If
   absent, exit 0 silently (plugin not in use on this project).
2. Read `.consensus/state.json`. If absent or `current_phase_index` is null, exit
   0 silently.
3. Look up the latest `gate-N-verdict.json` for the current phase. If
   `unanimous_pass: false`, emit a systemMessage reminding the parent agent that
   a gate is closed and a fix cycle is expected. Otherwise exit 0 silently.

The advisory mode is intentionally noise-free. It only speaks when a gate is
closed and the user's session may have drifted past it.

## Why SubagentStop, Not PreToolUse or PostToolUse

| Event | Reason rejected |
|---|---|
| PreToolUse | Fires on every tool call. Blocking tool calls during a fix cycle would break legitimate edits; the noise would be enormous. |
| PostToolUse | Same noise problem; runs after every tool call. |
| Stop | Fires when the parent agent stops. Too late — user already waiting. |
| **SubagentStop** | **Fires only when a subagent completes.** Scoped to the moments that matter for consensus — each gate check spawns three subagents; the hook has a natural cadence tied to gate progress. |
| PreCompact | Irrelevant — context-management event, not state-management. |

## Invariants

These invariants must hold through every gate evaluation. Violations indicate a
bug in the skill body or in `gate-check.sh`.

1. **All three votes present before gate computation.** Do not compute unanimity
   with two votes and a "we'll treat the missing one as PASS" fallback. If three
   votes are not written, exit 2.
2. **Unanimity is `all(PASS)`, not `not any(FAIL)`.** The two are equivalent when
   outcomes are binary, but the affirmative framing is easier to reason about and
   matches the Python CLI's `all(v.is_pass() for v in votes)`.
3. **Each fix cycle increments `fix_cycle_count` by exactly 1.** Do not skip
   counts; do not reset mid-phase.
4. **State file write after every phase transition.** No in-memory-only state.
5. **Evidence directory is idempotent.** Re-running a gate that already has
   `gate-1-vote.json` files overwrites them; it does not append.
