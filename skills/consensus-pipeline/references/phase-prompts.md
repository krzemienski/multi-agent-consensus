# Phase Prompts — The Four Default Templates

The Python CLI ships four default phase prompt templates in `src/consensus/config.py`
at lines 58-79. This reference is a verbatim port so the plugin skill can use the
same templates without importing Python. Every template uses three substitution
variables.

## Substitution Spec

Three placeholders, case-sensitive:

| Placeholder | Value at invocation time |
|---|---|
| `{role}` | The role's `title` field — e.g., `"Lead (Architecture & Consistency Specialist)"`, `"Alpha (Code & Logic Specialist)"`, `"Bravo (Systems & Functional Specialist)"` — sourced from `src/consensus/roles.py`. |
| `{target}` | The `--target` path, absolute. `/absolute/path/to/project` not `./project`. |
| `{phase}` | The phase name — e.g., `"audit"`. Used only by the fallback template. |

The skill MUST interpolate these before passing the prompt to the Task invocation.
The `run-agent-cli.sh` script does the same interpolation in bash.

## The Four Default Templates

### explore

```
You are {role}. Independently explore the codebase at {target}.
Map the architecture, identify patterns, and note areas of concern.
Report PASS if the codebase is well-understood, FAIL if critical areas are unclear.
```

Used at `config.py:59-63`. Purpose: build each role's mental model of the target
before any real audit. A FAIL here typically means the codebase is structurally
opaque (missing docs, inconsistent layout, circular imports) in a way that would
invalidate downstream findings.

### audit

```
You are {role}. Independently audit the code at {target}.
Check for: correctness, edge cases, error handling, security, performance.
Report PASS if code meets quality standards, FAIL with specific issues if not.
```

Used at `config.py:64-68`. This is the core review phase — where Alpha reads
lines, Lead examines cross-component contracts, and Bravo exercises the system.
Most FAILs occur here. The audit phase is where the `+= vs =` bug is caught.

### fix

```
You are {role}. Independently verify that fixes at {target} address all findings.
Check each fix against the original issue. Verify no regressions introduced.
Report PASS if all fixes are correct, FAIL with specific remaining issues.
```

Used at `config.py:69-73`. Note that the `fix` phase does NOT apply fixes — it
VERIFIES fixes already applied by the user (or an external fix-agent). The triad's
voting function is separate from the editing function by design. The fix phase
runs after the audit FAIL and applied fixes, checking that the fix actually
addresses the finding AND that it did not break anything else.

### verify

```
You are {role}. Final independent verification of {target}.
Run build, check endpoints, verify UI behavior, trace critical paths.
Report PASS only if everything works end-to-end, FAIL with evidence of problems.
```

Used at `config.py:74-78`. End-to-end sanity check. Bravo typically does the
heavy lifting here — actually running the target, checking that a full user
journey still works after all audit-phase fixes. Lead confirms cross-component
integration still holds. Alpha confirms no subtle logic regressions crept in
during the fix phase.

## Fallback Template

If a phase name is configured that is not one of the four defaults above AND the
project's `.claude/consensus.local.md` does not override `phase_prompts`, the skill
falls back to:

```
You are {role}. Validate {target} for phase '{phase}'. Report PASS or FAIL.
```

Ports `config.py:165-168`. This is intentionally generic so that custom phases
(e.g., a project that defines `migrate` or `rollout` phases) do not error out, but
they will not have the domain-specific guidance the four defaults carry. Users
should define their own prompt in `.claude/consensus.local.md` when adding custom
phases.

## Overriding Per-Project

A target project can override any of the four defaults by adding a `phase_prompts`
block to `.claude/consensus.local.md`:

```markdown
---
# ... other config ...
phase_prompts:
  audit: |
    You are {role}. Independently audit the iOS Swift code at {target}.
    Focus: ChatViewModel streaming semantics, ArgumentsBuilder argument ordering.
    Report PASS only if no += vs = bugs, no lastProcessedMessageIndex resets.
---
```

Port of `config.py:144-148`. Merged with defaults — fields not overridden keep the
default template.

## Why the Role Appears in the User Prompt AND the System Prompt

An agent's system prompt (from `agents/{role}.md` body) establishes its persona,
calibration, and OUTPUT FORMAT requirements. The user prompt (interpolated from
this file) provides the PER-INVOCATION context — which phase, which target, what
focus areas.

Restating the role in the user prompt is redundant for Claude but matters for the
CLI fallback path: when the skill runs via `claude --print --system-prompt FILE
"user prompt"`, the system prompt is a separate argument, and the user prompt is
the only context the completion sees besides the system prompt. Having `{role}`
in the user prompt makes each invocation self-documenting for log inspection.

## Substitution Order

When the skill or `run-agent-cli.sh` interpolates, order matters:

1. Substitute `{role}` first — uses the RoleDefinition.title field.
2. Substitute `{target}` — resolve to absolute path.
3. Substitute `{phase}` — the phase name string.

Do not substitute in a single pass with `sed -e s/.../.../g -e s/.../.../g` on
user-supplied phase names that might contain `{role}` or `{target}` literals — use
`python -c` or a dedicated function. The Python CLI uses
`template.format(role=..., target=..., phase=...)` which is safe.

## Evidence of the Templates

Grep to confirm the port against source:

```bash
grep -A4 'phase_prompts: dict' src/consensus/config.py
```

Output should match the four templates above. If it does not, update THIS reference;
the source is authoritative.
