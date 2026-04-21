# Role Invocation — Task-Primary Mode and CLI Fallback

The consensus pipeline invokes agents in two modes. Task-primary mode is the
default and the recommended path. CLI fallback mode exists for non-interactive
and debug scenarios.

## Task-Primary Mode (default)

In Task-primary mode, the skill emits a single assistant tool-use block containing
three Task tool invocations in parallel. The Claude Code runtime dispatches all
three subagents, each with its own system prompt loaded from `agents/{role}.md`.

This is the mode validated by Phase 00 VG-1 (three-parallel-Task independence
probe). Each subagent produces its final message, including the vote JSON file
write, and returns. Only after all three return does the parent skill see any
subagent's output — the runtime does not interleave partial results.

### Why parallel tool-use, not sequential assistant turns

If the skill issues Task(lead) in assistant turn 1, then Task(alpha) in assistant
turn 2, then Task(bravo) in assistant turn 3, the context for turns 2 and 3 will
contain earlier subagents' tool_result messages. Alpha's invocation would then
see Lead's vote, silently making Alpha's "independent" conclusion dependent on
Lead's reasoning. This violates the consensus pattern.

The correct pattern is a SINGLE assistant turn containing a SINGLE tool-use block
with THREE `tool_use` entries. The runtime batches the three calls and returns
all three tool_results at once, so no subagent sees another's output.

Verification: `reality-probes/task-tool-agent-loading.md` (single-agent) and
`e2e-evidence/vg1-agent-{a,b,c}.txt` (three-parallel). If you suspect this
invariant is broken, re-run the VG-1 probe against the current plugin branch.

### Parameters per Task call

For the Lead invocation:

- `subagent_type`: `"lead"` (must match `agents/lead.md` frontmatter `name:`)
- `description`: a 3-5 word summary, e.g., `"Lead audit gate 1"`
- `prompt`: the interpolated phase-prompt from `references/phase-prompts.md` with
  `{role}`, `{target}`, `{phase}` substituted. Append env-var context so the
  agent knows where to write its vote JSON:
  ```
  Export CONSENSUS_TARGET=<target>, CONSENSUS_PHASE=<phase>, CONSENSUS_GATE_NUMBER=<N>.
  Write your vote JSON per your system prompt's OUTPUT FORMAT section to:
    $CONSENSUS_TARGET/.consensus/evidence/$CONSENSUS_PHASE/lead/gate-$CONSENSUS_GATE_NUMBER-vote.json
  ```

Repeat for Alpha and Bravo with their respective paths.

## CLI Fallback Mode

CLI mode spawns `claude --print --system-prompt <agents/ROLE.md-body> <prompt>` as
a bash subprocess for each agent. The three subprocesses can still run in parallel
via a background-job pattern or `xargs -P 3`. This mode ports `gate.py:61-76`.

### When to use CLI fallback

1. **Non-interactive / headless contexts.** A CI run invoking `claude -p` with
   `--input-format text` cannot emit interactive tool-use blocks. CLI fallback
   runs as three independent subprocesses.
2. **Debugging.** If a specific agent keeps voting FAIL and you want to reproduce
   the invocation in isolation, `run-agent-cli.sh lead <target> <phase>` gives
   you a single completion you can re-run and inspect.
3. **Python CLI parity.** The existing `gate.py` uses CLI mode. Keeping it working
   is a regression test (VG-12 in the plan).

### The script: run-agent-cli.sh

Signature:

```
run-agent-cli.sh <role> <target> <phase> <model> <system-prompt-file> <user-prompt>
```

Behavior:

1. Validate inputs — role must be one of `lead|alpha|bravo`; system-prompt-file must
   exist; model must be one of `opus|sonnet|haiku|<full-model-name>`.
2. Extract the agent body from `agents/<role>.md` (strip frontmatter with sed
   between the two `---` delimiters) and write to a temp file.
3. Run `claude --print --model <model> --system-prompt "$BODY" "$USER_PROMPT"` with
   `timeout_seconds` from config.
4. Pipe stdout through `parse-vote-response` logic (strip ```json fences) and
   write to `$TARGET/.consensus/evidence/$PHASE/$ROLE/gate-$N-vote.json`.
5. Exit 0 on success, non-zero on timeout or process failure.

### Parallel execution in CLI mode

Bash's `wait` with PID tracking:

```bash
run-agent-cli.sh lead  "$target" "$phase" opus   agents/lead.md  "$prompt" &
PID_LEAD=$!
run-agent-cli.sh alpha "$target" "$phase" sonnet agents/alpha.md "$prompt" &
PID_ALPHA=$!
run-agent-cli.sh bravo "$target" "$phase" sonnet agents/bravo.md "$prompt" &
PID_BRAVO=$!
wait "$PID_LEAD" "$PID_ALPHA" "$PID_BRAVO"
```

All three run as independent processes, each re-authenticates against Anthropic
independently, and no process sees another's output.

## Decision Rules

The skill auto-selects invocation mode:

1. If `.claude/consensus.local.md` sets `invocation_mode: cli` explicitly → CLI.
2. If `$CLAUDE_CODE_REMOTE` env var is set (indicating headless remote session)
   → CLI. Detected via the plugin-dev:hook-development skill convention.
3. Otherwise → Task-primary.

A Task-primary invocation that fails with "parallel tool-use not supported in
this context" retries with CLI mode for the same gate, captured in the fix-cycle
counter. This is the auto-fallback path.

## Tool-Scoping Differences

| Concern | Task mode | CLI mode |
|---|---|---|
| `tools:` restriction enforced | Yes (runtime checks agent frontmatter) | No (claude --print ignores tools array in system prompt) |
| Auth | Inherited from parent session | Fresh re-auth per subprocess |
| Context cost | Cheaper (parent session cache reuse) | More expensive (cold-start per subprocess) |
| Dispatch | Single runtime step | Three OS processes |
| Debug trace | Limited — tool_result is the only output | Full — stdout/stderr per process, inspectable |

The tool-scoping difference matters for Bravo specifically. In Task mode, Bravo's
`tools: ["Read", "Grep", "Glob", "Bash"]` is enforced — Bravo cannot accidentally
call Write or Edit even if the agent tries. In CLI mode, there is no enforcement;
the system prompt is the only constraint. This is acceptable because the CLI
fallback is a debug/edge mode, not the default.

## Example Invocations

### Task mode (what the skill produces in one assistant turn)

Pseudo-XML representation of the tool-use block:

```xml
<tool_use>
  <Task subagent_type="lead"  prompt="{lead interpolated phase-prompt}"  description="Lead audit gate 1"/>
  <Task subagent_type="alpha" prompt="{alpha interpolated phase-prompt}" description="Alpha audit gate 1"/>
  <Task subagent_type="bravo" prompt="{bravo interpolated phase-prompt}" description="Bravo audit gate 1"/>
</tool_use>
```

All three in ONE assistant turn.

### CLI mode (what run-agent-cli.sh does under the hood)

```bash
BODY_LEAD=$(sed -n '/^---$/,/^---$/!p' agents/lead.md | tail -n +2)
claude --print --model opus --system-prompt "$BODY_LEAD" \
  "You are Lead... Validate /path/to/target for phase audit. ..." \
  > .consensus/evidence/audit/lead/gate-1-vote.json.raw
```

Same pattern for Alpha and Bravo, backgrounded via `&`, collected with `wait`.

## Invariants

1. **Exactly one mode per gate.** Do not mix Task and CLI for the three agents of
   a single gate check — that breaks the timing invariant required for parallel
   independence.
2. **System prompts are byte-identical across modes.** The Task path loads
   `agents/{role}.md` via the Claude Code runtime; the CLI path strips frontmatter
   and passes the body as `--system-prompt`. The body content must be identical
   so both modes produce comparable votes.
3. **Vote JSON paths are identical across modes.** Regardless of which mode
   produced the vote, it lands at
   `.consensus/evidence/<phase>/<role>/gate-<N>-vote.json`. `gate-check.sh` is
   mode-agnostic.
