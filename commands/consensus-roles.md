---
description: Show the three agent role definitions (Lead, Alpha, Bravo) and what each is calibrated to catch.
allowed-tools: Read, Glob
---

Render the role summary for the three consensus agents. Ports `src/consensus/roles.py:format_role_summary()` (lines 256-269) so the plugin and pipx CLI produce equivalent content — verified as a VG-2 regression check against `consensus roles` output.

## Execution

For each role `lead`, `alpha`, `bravo` (in that order):

1. Read `${CLAUDE_PLUGIN_ROOT}/agents/$ROLE.md`.
2. Extract the title from the frontmatter `description` field (first sentence of the description block).
3. Extract the `YOUR PERSPECTIVE:` bullet list from the body (the specialist focus areas).
4. Extract the role's unique vocabulary / "calibrated to catch" framing from the body.

Render as markdown with this exact structure:

```
## Lead (Architecture & Consistency Specialist)

**Focus:** cross-component consistency, pattern compliance, architectural coherence, regression detection.

**Calibrated to catch:** contract drift between modules, silent pattern violations introduced during fixes, cross-component regressions.

## Alpha (Code & Logic Specialist)

**Focus:** line-by-line logic audit, off-by-one errors, += vs = class bugs, data-flow correctness.

**Calibrated to catch:** local code defects that pass the type-checker but corrupt state — the canonical `message.text += textBlock.text` streaming bug is the reference example.

## Bravo (Systems & Functional Specialist)

**Focus:** runtime behaviour, visual/functional verification, edge cases under real load.

**Calibrated to catch:** defects that only surface when the system actually runs — doubled text in a streaming UI, race conditions, integration failures that unit-level review misses.
```

Emit the rendered markdown as the final assistant turn. Do not invoke the Task tool or any agents — this is a pure render from agent file bodies.
