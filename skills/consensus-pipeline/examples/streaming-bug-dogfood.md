# Dogfood Walkthrough — Catching the ChatViewModel += vs = Bug

A narrated end-to-end run of the consensus pipeline against `examples/streaming-audit/`,
where Alpha catches the historical `ChatViewModel.swift:926` streaming bug and
Bravo catches the lastProcessedMessageIndex reset. This is the load-bearing
dogfood for the plugin — if it does not catch this bug, the plugin is not shippable.

## Setup

The target is `examples/streaming-audit/`, which contains `ChatViewModel.swift`
with two known bugs documented in its `README.md`:

1. Line 926: `message.text += textBlock.text` — should be `=`, not `+=`, because
   `textBlock.text` already contains the full accumulated content from prior
   textDelta events. The `+=` causes duplication: "Four.Four." instead of "Four."
2. On stream end: `self.lastProcessedMessageIndex = 0` — should not reset. The
   reset replays all prior messages.

A reference-fixed version is at `ChatViewModel.swift.fixed` for post-fix
comparison; it is NOT loaded by the sample run.

## Phase 1 of the run — audit

User invokes:

```
/consensus-run --target ./examples/streaming-audit --phases audit,verify
```

The skill loads `.claude/consensus.local.md` if present, falling back to defaults.
It enters the audit phase first. Gate counter starts at 1.

The skill emits a SINGLE assistant turn containing three parallel Task calls:

```
Task(subagent_type='lead',  prompt=<audit template with role=Lead, target=./examples/streaming-audit, phase=audit>)
Task(subagent_type='alpha', prompt=<audit template with role=Alpha, target=...>)
Task(subagent_type='bravo', prompt=<audit template with role=Bravo, target=...>)
```

All three dispatch in parallel.

### What Lead sees and reports

Lead's system prompt (from `agents/lead.md`) directs it to examine cross-component
consistency, pattern compliance, architectural coherence. Lead reads
`ChatViewModel.swift` top to bottom, checks that the accumulation pattern matches
the rest of the codebase's streaming handlers (in the real project — for the
dogfood sample, there's only the one file, so Lead's architectural focus has
limited purchase).

Lead's typical vote on the broken sample:

```json
{
    "role": "lead",
    "outcome": "FAIL",
    "reasoning": "The streaming accumulation pattern at line 926 uses += but the
    upstream textBlock.text contract is 'full accumulated content from textDelta
    events', per the Anthropic SDK docs referenced in the header comment. The two
    contracts are inconsistent — this is an architectural coherence violation.",
    "findings": [
        "ChatViewModel.swift:926 — += operator incompatible with 'authoritative update' textBlock.text contract",
        "Reset at stream-end (lastProcessedMessageIndex = 0) is inconsistent with append-only message-list patterns elsewhere in the SDK integration"
    ],
    "evidence_paths": [
        "examples/streaming-audit/ChatViewModel.swift:926",
        "examples/streaming-audit/README.md:77-85 (documented contract)"
    ],
    "duration_seconds": 42.1,
    "voted_at": "2026-04-20T14:22:31Z"
}
```

### What Alpha sees and reports

Alpha's system prompt calibrates it for line-by-line logic review, with explicit
guidance on the `+= vs =` PRINCIPLE. Alpha walks through the textDelta → textBlock
handler and identifies the exact line.

Alpha's typical vote:

```json
{
    "role": "alpha",
    "outcome": "FAIL",
    "reasoning": "Line 926 uses += to append textBlock.text, but textBlock.text
    already contains the full accumulated content from prior textDelta events.
    This causes text duplication. The fix is =, not +=. The same class of bug is
    described in the Alpha role's PRINCIPLE block.",
    "findings": [
        "ChatViewModel.swift:926 — message.text += textBlock.text should be message.text = textBlock.text",
        "The assistant event's textBlock is authoritative; it contains full accumulated content",
        "Stream-end handler resets lastProcessedMessageIndex to 0, replaying all messages"
    ],
    "evidence_paths": [
        "ChatViewModel.swift:926",
        "ChatViewModel.swift:<line of the reset>"
    ],
    "duration_seconds": 58.7,
    "voted_at": "2026-04-20T14:22:35Z"
}
```

Alpha is the role designed to catch this specific bug.

### What Bravo sees and reports

Bravo's system prompt directs it to run the system — build, execute, inspect
output. For the dogfood sample, Bravo may not be able to actually build Swift
(unless the validation machine has `swift` on PATH); when it can't, Bravo analyzes
what WOULD happen under real conditions, per the VERIFICATION PRINCIPLE in its
system prompt.

Bravo's typical vote:

```json
{
    "role": "bravo",
    "outcome": "FAIL",
    "reasoning": "Analyzing the streaming handler under a 'What is 2+2?' input:
    the textBlock at event 1 carries 'Four.' After line 926 executes, message.text
    becomes 'Four.' The textBlock at event 2 carries 'Four.' (same full content,
    authoritative). After line 926 executes again, message.text becomes
    'Four.Four.' This is a user-visible duplication bug.",
    "findings": [
        "Simulated input 'What is 2+2?' produces 'Four.Four.' during streaming — a visible UI duplication",
        "After stream end, the lastProcessedMessageIndex reset causes the full conversation replay, not just the new message"
    ],
    "evidence_paths": [
        "ChatViewModel.swift:926",
        "ChatViewModel.swift:<reset line>",
        "Simulation trace (inline): textBlock event 1 'Four.' → message 'Four.'; event 2 'Four.' → message 'Four.Four.'"
    ],
    "duration_seconds": 71.2,
    "voted_at": "2026-04-20T14:22:42Z"
}
```

## Gate 1 merge

`scripts/gate-check.sh ./examples/streaming-audit audit 1` reads the three vote
JSONs, computes `unanimous_pass = all(v.outcome == "PASS")`, and writes
`gate-1-verdict.json`:

```json
{
    "phase_name": "audit",
    "gate_number": 1,
    "votes": [ /* Lead, Alpha, Bravo */ ],
    "unanimous_pass": false,
    "fix_cycle_count": 0,
    "checked_at": "..."
}
```

Exit code 1. The skill prints the findings to the user and enters the fix cycle.

## Fix cycle

The user (or a configured fix_agent) applies the canonical fix. In the dogfood,
that's:

```
cp examples/streaming-audit/ChatViewModel.swift.fixed examples/streaming-audit/ChatViewModel.swift
```

The user signals fix-applied.

## Gate 2

The skill re-invokes all three agents with `fix_cycle_count=1`. All three now see
the fixed source. Each produces a PASS vote with reasoning like "Line 926 now
uses = as expected. The accumulation pattern matches the authoritative-update
contract." `gate-2-verdict.json` has `unanimous_pass: true, fix_cycle_count: 1`.
Exit 0. Audit phase marked PASSED. State file updated.

## Phase 2 — verify

The skill advances to the verify phase. Gate counter increments to 3. The same
three-parallel-Task pattern runs with the verify-phase prompt template. Each agent
confirms no regressions. All three vote PASS on gate-3. Verify phase PASSED.

## Final state

`state.json` shows both phases `status: "passed"`, `completed_at` timestamps,
full gate_results history. `manifest.json` lists all evidence artifacts — six
vote JSONs (three agents × two phases, plus three for the fix-cycle gate-2), three
verdict JSONs (gate-1, gate-2, gate-3), plus any inline evidence the agents
produced.

## Total completions spent

- Gate 1 (audit, first cycle): 3 completions
- Gate 2 (audit, fix cycle): 3 completions
- Gate 3 (verify): 3 completions
- **Total: 9 completions** for this minimal 2-phase, 1-fix-cycle dogfood.

A full 4-phase run with one fix cycle per phase: ~24 completions. Well under the
36-completion budget established in the plan's Phase 05 cost ceiling.

## What a FAIL dogfood would look like

If Alpha PASSed the broken sample, that is a CRITICAL finding — the system prompt
did not load, or the prompt interpolation dropped the target path, or the sample
is not actually broken. The plan's VG-9 gate has an explicit mitigation: invoke
`sequential-analysis` skill to root-cause before retrying. Three things to check,
in order:

1. The sample is actually broken. `grep '+=' examples/streaming-audit/ChatViewModel.swift`
   should return the line at 926.
2. Alpha's system prompt loaded. Inspect Alpha's vote JSON — its `reasoning` should
   use phrases like "line-by-line", "accumulation pattern", or "PRINCIPLE". If it
   reads like a generic code review, the prompt did not load.
3. The phase-prompt interpolation was correct. Inspect the raw prompt passed to
   the Task call — `{target}` must have been resolved to the absolute path of
   `examples/streaming-audit`.

If all three check out and Alpha still PASSes, the agent is miscalibrated. File
an issue upstream.

## Success criteria — matches plan's VG-9

- Alpha vote `outcome: "FAIL"`
- Alpha `findings` array contains a string with both `"+="` AND `"ChatViewModel"`
- `gate-1-verdict.json` `unanimous_pass: false`
- Three `voted_at` timestamps within ~30s of each other (confirms parallel
  dispatch)
- After fix, gate-2 `unanimous_pass: true, fix_cycle_count: 1`
- Verify phase unanimous PASS on the first gate
- `state.json.phases[*].status` all equal `"passed"`
- Total completions consumed ≤ 36 (Phase 05 cost ceiling)
