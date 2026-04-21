# Evidence Schema — Directory Layout and JSON Shapes

This reference is the single source of truth for every file the consensus pipeline
reads or writes. JSON shapes match `src/consensus/models.py` at ce87eae. Any
divergence between this document and `models.py` is a bug in this document.

## Directory Layout

Relative to the target repository being validated (the path passed as `--target`):

```
<target>/
├── .claude/
│   └── consensus.local.md         # Optional config (frontmatter + markdown)
└── .consensus/
    ├── state.json                 # PipelineState — top-level run tracker
    └── evidence/
        ├── manifest.json          # Run-level evidence index
        ├── <phase-1-name>/
        │   ├── lead/
        │   │   ├── gate-1-vote.json
        │   │   └── gate-2-vote.json     # if fix cycle occurred
        │   ├── alpha/
        │   │   ├── gate-1-vote.json
        │   │   └── gate-2-vote.json
        │   ├── bravo/
        │   │   └── gate-1-vote.json     # ...
        │   ├── gate-1-verdict.json      # merged GateResult
        │   └── gate-2-verdict.json
        ├── <phase-2-name>/
        │   └── ...
        └── <phase-N-name>/
            └── ...
```

Gate numbers are GLOBAL across the pipeline run, not per-phase. A 4-phase run with
no fix cycles produces gate-1 under phase-1, gate-2 under phase-2, gate-3 under
phase-3, gate-4 under phase-4. A run where phase-1 required one fix cycle produces
gate-1 and gate-2 under phase-1, gate-3 under phase-2, etc. This matches
`orchestrator.py:131 self._gate_counter += 1`.

## Vote JSON

Path: `<target>/.consensus/evidence/<phase>/<role>/gate-<N>-vote.json`

One file per agent per gate. Written by the subagent itself (skill instructs it
in the user-prompt). Shape matches `models.py:Vote` at lines 61-92:

```json
{
    "role": "lead",
    "outcome": "PASS",
    "reasoning": "2-3 sentence summary of the agent's assessment.",
    "findings": [
        "specific finding 1",
        "specific finding 2"
    ],
    "evidence_paths": [
        "src/foo.py:42",
        "screenshot: .consensus/evidence/audit/bravo/login-render.png"
    ],
    "duration_seconds": 87.3,
    "voted_at": "2026-04-20T14:22:31.123456Z"
}
```

### Fields

| Field | Type | Required | Notes |
|---|---|---|---|
| `role` | `"lead" \| "alpha" \| "bravo"` | yes | Must match the directory path segment. |
| `outcome` | `"PASS" \| "FAIL"` | yes | Any string other than `"PASS"` is treated as FAIL (`gate.py:146`). |
| `reasoning` | string | yes | 2-3 sentence summary. Empty string is allowed but discouraged. |
| `findings` | array of strings | default `[]` | Each string should cite a file:line or concrete observation. |
| `evidence_paths` | array of strings | default `[]` | File paths, URLs, or inline evidence identifiers. Note: the Python CLI's `gate.py:153` has a known bug reading this field as `"evidence"` instead of `"evidence_paths"` — agents emitting the correct schema field get evidence-paths dropped by the Python CLI. The plugin's `merge-votes.sh` reads `evidence_paths` correctly. |
| `duration_seconds` | number | default `0.0` | Elapsed time for the agent. |
| `voted_at` | ISO-8601 UTC timestamp | default "now" | Used to verify the three agents ran in parallel (timestamps within ~30s of each other). |

### Why evidence_paths and findings are separate arrays

`findings` are human-readable issue descriptions. `evidence_paths` are pointers to
the artifacts supporting those findings. A vote can have `findings=["the login
button is grayed out"]` with `evidence_paths=[".consensus/evidence/audit/bravo/login.png"]`.
This separation lets report-rendering code display findings without having to parse
ad-hoc references out of the finding strings.

## GateResult JSON

Path: `<target>/.consensus/evidence/<phase>/gate-<N>-verdict.json`

Produced by `scripts/merge-votes.sh` after all three vote JSONs are written. Shape
matches `models.py:GateResult` at lines 123-163:

```json
{
    "phase_name": "audit",
    "gate_number": 3,
    "votes": [
        { /* Lead Vote object */ },
        { /* Alpha Vote object */ },
        { /* Bravo Vote object */ }
    ],
    "unanimous_pass": false,
    "evidence": [
        { /* Evidence object */ }
    ],
    "fix_cycle_count": 0,
    "checked_at": "2026-04-20T14:22:35.678901Z"
}
```

### Fields

| Field | Type | Required | Notes |
|---|---|---|---|
| `phase_name` | string | yes | Must match the parent directory name. |
| `gate_number` | int | yes | Global gate counter (not per-phase). |
| `votes` | array of Vote | yes | Exactly three elements, one per role, in order lead/alpha/bravo. |
| `unanimous_pass` | boolean | yes | `all(v.outcome == "PASS" for v in votes)`. |
| `evidence` | array of Evidence | default `[]` | File-based or inline artifacts. May be empty if agents wrote votes without separate evidence. |
| `fix_cycle_count` | int | default 0 | 0 on the first gate for a phase; incremented on each fix cycle. |
| `checked_at` | ISO-8601 UTC | default "now" | Time the merge script produced this verdict. |

## Evidence JSON (embedded in GateResult.evidence)

Shape matches `models.py:Evidence` at lines 94-121:

```json
{
    "evidence_type": "code_analysis",
    "role": "alpha",
    "title": "gate-3-vote-alpha",
    "content": "Inline content, e.g. a curl response body or a code snippet.",
    "file_path": null,
    "phase_name": "audit",
    "collected_at": "2026-04-20T14:22:35.500000Z"
}
```

### evidence_type values

From `models.py:EvidenceType` at lines 48-58:

- `build_log` — compiler/linker output
- `screenshot` — rendered UI capture
- `curl_output` — HTTP response body + headers
- `code_analysis` — code snippet or LSP finding
- `diff` — git diff or patch
- `process_check` — `ps`, `lsof`, or `netstat` output
- `test_output` — test runner output (note: functional-validation forbids test files;
  this type exists for porting the Python CLI but plugin-run evidence should never
  populate it — if agents produce this type, treat as code_analysis or curl_output)
- `custom` — fallback for anything else

Either `content` (inline string) or `file_path` (pointer to file on disk) is present;
not both. Populated by `evidence.py:record_file` vs `evidence.py:record_inline`.

## PipelineState JSON

Path: `<target>/.consensus/state.json`

Top-level run tracker. Written after every phase transition and every fix cycle.
Shape matches `models.py:PipelineState` at lines 238-294:

```json
{
    "schema_version": 1,
    "target_path": "/abs/path/to/target",
    "phases": [
        {
            "name": "explore",
            "description": "Map the codebase, understand architecture, identify areas of concern",
            "prompt_template": "You are {role}. Independently explore...",
            "status": "passed",
            "gate_results": [ /* GateResult objects */ ],
            "started_at": "2026-04-20T14:10:00Z",
            "completed_at": "2026-04-20T14:15:00Z",
            "max_fix_cycles": 3
        },
        {
            "name": "audit",
            "status": "fix_cycle",
            "gate_results": [ /* gate-1 FAIL, gate-2 PASS */ ],
            "started_at": "...",
            "completed_at": null,
            "max_fix_cycles": 3
        }
    ],
    "current_phase_index": 1,
    "started_at": "2026-04-20T14:10:00Z",
    "completed_at": null
}
```

### PhaseStatus values

From `models.py:PhaseStatus` at lines 37-45:

- `pending` — not yet started
- `in_progress` — between phase start and first gate check
- `gate_check` — a gate check is currently running
- `passed` — unanimous gate PASS; advance to next phase
- `failed` — max fix cycles exhausted OR hard gate error (exit 2)
- `fix_cycle` — most recent gate was FAIL and fix cycle has been entered

### schema_version

Added by this plugin (new in v0.2.0). The Python CLI ignores unknown fields, so
writing `schema_version: 1` is backward-compatible. Future schema evolutions increment
this number; the plugin reads it to decide which parser to use.

## manifest.json

Path: `<target>/.consensus/evidence/manifest.json`

Written at pipeline completion by `evidence.py:write_manifest`. Indexes every
evidence artifact in the run.

```json
{
    "target": "/abs/path/to/target",
    "run_started_at": "2026-04-20T14:10:00Z",
    "run_completed_at": "2026-04-20T14:45:00Z",
    "artifacts": [
        {
            "path": ".consensus/evidence/audit/alpha/gate-1-vote.json",
            "evidence_type": "code_analysis",
            "role": "alpha",
            "phase_name": "audit",
            "gate_number": 1,
            "collected_at": "2026-04-20T14:22:31Z"
        }
    ],
    "total": 42
}
```

## Config — .claude/consensus.local.md

Per-project configuration. Frontmatter parsed with `sed` and `grep` by
`scripts/gate-check.sh` (no YAML runtime needed). Schema:

```markdown
---
enabled: true
agents:
  lead:
    model: opus
    timeout_seconds: 300
    temperature: 0.0
  alpha:
    model: sonnet
    timeout_seconds: 300
    temperature: 0.0
  bravo:
    model: sonnet
    timeout_seconds: 300
    temperature: 0.0
phases: [explore, audit, fix, verify]
max_fix_cycles: 3
parallel_agents: true
invocation_mode: task  # task | cli
require_unanimous: true
require_evidence: true
evidence_dir: .consensus/evidence
state_file: .consensus/state.json
fix_agent: null  # optional subagent_type to auto-apply fixes
---

# Consensus Configuration

Project-specific overrides. Absent fields fall back to defaults matching
`src/consensus/config.py:ConsensusConfig`.
```

## Invariants

1. Every vote JSON file is referenced by the corresponding verdict JSON.
2. Every verdict JSON is referenced by the phase's `gate_results` in state.json.
3. Every phase in state.json has a name matching a directory under
   `.consensus/evidence/`.
4. manifest.json enumerates every file present in the evidence tree at run
   completion.
5. `gate_number` is globally unique within a run. `phase_name + gate_number + role`
   is unique across vote files.
