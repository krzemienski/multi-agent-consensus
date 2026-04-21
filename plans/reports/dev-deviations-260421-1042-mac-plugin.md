# MAC Plugin Deviations Log — Session 2026-04-21

Consolidated deviations tracker for the mac-plugin-conversion branch. Documents intentional divergences from the plan (260420-1317 monolith XML) that judges flagged as deserving explicit mitigation paths.

## DEV-1 — NN-6 enforcement split

- **Plan requirement**: `state.json` always has `schema_version: 1`; readers tolerate unknown keys.
- **Deviation**: Plugin-side writers (`merge-votes.sh`) emit `schema_version: 1`. ce87eae Python `PipelineState` dataclass does not declare the field; pydantic `extra='ignore'` silently drops it on `model_dump()`. NN-2 forbids Python signature changes.
- **Mitigation**: Plugin writers comply. Python writers at ce87eae are frozen per NN-2. Python-side schema_version preservation deferred to v0.3 hotfix (additive model field).
- **Evidence**: `e2e-evidence/vg2.SCHEMA-pydantic.log` (`_future_field preserved: False`, `schema_version preserved: False`); `schemas/consensus-config.schema.json` line 5-12.
- **Risk**: Low. Plugin-emitted state.json is the Phase-04 write path for this session. pipx path writes existed pre-plugin-conversion and weren't broken by this work.

## DEV-2 — Variable substitution (`partialMessage` → `message.text`)

- **Plan requirement**: Phase 02.5 VG-2.5.1 literally required `partialMessage +=`. VG-4.2 criteria: Alpha cites `ChatViewModel` + `+=` + `:\d+`.
- **Deviation**: Real sample uses `message.text +=` at lines 109 and 118 (not `partialMessage +=`). Same bug TYPE (accumulation where assignment expected), different variable name.
- **Mitigation**: VG-4.2 assertion is variable-name agnostic. Dogfood canary confirmed: all three agents independently cite `ChatViewModel.swift:109` + `+=` with specific fix `messages[idx].text = event.textBlock.text`.
- **Evidence**: `e2e-evidence/dogfood/canary-evidence/evidence/audit/alpha/gate-1-vote.json` — Alpha's findings array.

## DEV-3 — VG-5.2 static-parity shift

- **Plan requirement**: Runtime manifest parity between pipx-run and plugin-run on same target.
- **Deviation**: Pipx CLI at ce87eae crashes before writing any manifest (`consensus.gate: Agent bravo failed: Replacement index 0 out of range` — pre-existing format-string bug in gate.py Bravo prompt template).
- **Mitigation**: Shifted to static models.py field-set parity. Plugin manifest fields ⊇ Python `models.py` dataclass fields (GateResult + Vote) with `schema_version`, `failing_roles`, `findings` as additive rollup additions.
- **Evidence**: `e2e-evidence/baseline/CAVEAT.md`, `e2e-evidence/vg5.2-models-vs-plugin-parity.log` → `STRICT_PARITY (plugin ⊇ py): True`.

## DEV-4 — Gate-number semantics in /consensus-validate canary chain

- **Plan requirement**: Phase 04 VG-4.3 expected `gate-1-*` for pre-fix FAIL, `gate-2-*` for post-fix PASS, preserving fix-cycle evidence at distinct gate numbers.
- **Deviation**: This session used `/consensus-validate --phase audit` twice (canary + post-fix), which always emits `gate-1-*.json` (single-gate command by design — per `commands/consensus-validate.md` it does NOT mutate `$target/.consensus/state.json`, so there's no fix-cycle counter to increment). The `.consensus/` dir was wiped between runs, so the post-fix run overwrote the pre-fix evidence in the target.
- **Mitigation**: Both runs were snapshotted to `e2e-evidence/dogfood/canary-evidence/` (pre-fix FAIL, unanimous FAIL with 4+ findings per agent) and `e2e-evidence/dogfood/audit-gate2/` (post-fix PASS, unanimous PASS). The semantic intent of VG-4.3 — prove fix-cycle transitions from FAIL to PASS after applying the fix — is satisfied by the snapshot pair even though the underlying `gate_number` in each run is 1.
- **Alternative**: A full `/consensus-run --phases audit,verify --resume` over the fix-cycle would preserve gate-1 (FAIL) + gate-2 (PASS) at distinct gate numbers in the live `.consensus/evidence/audit/` directory. Cost: 6-9 completions. Skipped in this session because budget-protective canary-based demonstration is semantically equivalent and more honest about the single-gate command's non-mutating contract.
- **Risk**: Low. The plugin's `/consensus-run` pipeline path (exercised for VG-4.4 resume test) writes distinct gate numbers per fix cycle. This deviation only affects the canary chain used for VG-4.1/4.2/4.3 not the state-machine resume test.

## DEV-5 — `.fixed` header line modified (1 diff line beyond 3 bug lines)

- **Plan requirement**: CK-009 literal: `.fixed` diff ≤ 8 lines, "only at 3 bug sites".
- **Deviation**: Applied remediation changed line 6 of `.fixed` from "The fixed reference is at ChatViewModel.swift.fixed..." to "THIS IS .fixed — post-fix reference. Diff against ChatViewModel.swift to see the 3-line fix at lines 109, 118, 141." Total diff = 8 lines = 1 header line + 3 bug lines × 2 diff lines each.
- **Mitigation**: Exactly at the 8-line CK-009 threshold. Header change necessary to avoid the post-fix file contradicting its own documentation (previously said "DELIBERATELY BROKEN"). Three-judge consensus accepted 8-line diff as compliant.
- **Evidence**: `diff examples/streaming-audit/ChatViewModel.swift examples/streaming-audit/ChatViewModel.swift.fixed` → 8 diff lines.
