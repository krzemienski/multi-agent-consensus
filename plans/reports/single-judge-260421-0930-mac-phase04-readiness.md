# Judge Report — MAC Phase-04 Readiness (Single-Perspective Fallback)

**IMPORTANT:** This is NOT three-judge consensus. Three parallel opus judge agents were dispatched per `/sadd:judge-with-debate` and ALL THREE returned `API Error 429 (rate_limit)` before writing any report to disk. Per-agent tool_uses at rate-limit (39/16/2 of a planned ~40 each) confirm the agents began reading the solution but were cut off before synthesis. `.specs/reports/` is empty. This report is the single-perspective fallback using the meta-judge's evaluation specification.

**Plugin under review:** `multi-agent-consensus` at branch `mac-plugin-conversion` HEAD `c61e9e9`
**Evaluation specification source:** meta-judge (agentId `ae3d223b0c07e0874`), produced 2026-04-21
**Decision space:** GO / GO WITH REMEDIATION / NO-GO

---

## Checklist (CK-001 .. CK-024)

### Essential (CK-001..CK-013 — hard_rule)

| ID | Answer | Evidence |
|----|--------|----------|
| CK-001 | YES | `e2e-evidence/vg3.2-plugin-validator-verdict.md` records APPROVED, zero P0/P1, two P2 doc drifts only. |
| CK-002 | YES | `e2e-evidence/vg2.SCHEMA-pydantic.log` line 1 `raw top-level keys: [...,'_future_field','_future_nested','schema_version',...]`; line 4 `model_validate: OK`; final line `SCHEMA_FORWARD_COMPAT_OK`. Confirms pydantic tolerates unknown fields. |
| CK-003 | YES | `e2e-evidence/vg2.CFG-drift-diff.log` → `LOADERS_AGREE`; `vg2.CFG-schema-validation.log` → `BOTH_LOADERS_VALIDATE_AGAINST_SCHEMA` (both yaml and frontmatter valid). |
| CK-004 | YES | `e2e-evidence/baseline/python-signatures.txt` has 28 lines of `^(def\|class)` entries; `python-sha256.txt` has 8 SHA-256 lines; `pipx-version.txt` → `Version: 0.1.0`; `pipx-roles.txt` 2090B with Lead/Alpha/Bravo blocks. |
| CK-005 | YES | `jq -e '.properties.schema_version.const == 1'` returns true; `jq -e '.additionalProperties == true'` at root returns true. |
| CK-006 | YES | `jq -e '.properties.gate.properties.require_unanimous.default == true'` returns true. |
| CK-007 | YES | `agents/{lead,alpha,bravo}.md` each contain literal `INDEPENDENCE REQUIREMENT:` block with `You have NO visibility into what [peer1] or [peer2] found.` Specific, not generic. |
| CK-008 | YES | `sed -n '109p;118p;141p' ChatViewModel.swift`: `messages[idx].text += event.textBlock.text` (109), `fresh.text += event.textBlock.text` (118), `self.lastProcessedMessageIndex = 0` (141). Both bug types live at exact documented lines. |
| CK-009 | **NO** (literal) / YES (functional) | `diff broken.swift .fixed` produces **71 diff lines** — NOT 3-8 as VG-2.5.2 criteria required. The divergence is mostly comment stripping (file-level headers, MARK sections, invariant block comments) not scope creep in the fix. Bugs ARE removed: `.fixed` has 0 live `+=` matches and 0 live LPMI resets. Literal CK-009 fails; functional intent met. |
| CK-010 | YES | Reflexion report (this session, prior turn) + `e2e-evidence/vg2.SCHEMA-pydantic.log` document DEV-1 naming + cause (`pydantic default extra='ignore' silently drops both on model_dump`) + scope (Python writers at ce87eae don't emit schema_version; plugin writers do). Mitigation path: document split; plugin-side assertion at read. |
| CK-011 | YES | Reflexion report acknowledges DEV-2. VG-4.2 detector pattern is `ChatViewModel` + `+=` + `:\d+` — all three match the sample at lines 109/118 (`grep` verified in prior turns). Literal plan variable name `partialMessage` was speculative spec text; `message.text` is the real bug. |
| CK-012 | YES | `e2e-evidence/baseline/CAVEAT.md` documents DEV-3: "runtime parity is impossible because pipx at ce87eae has a pre-existing `Agent bravo failed: Replacement index 0 out of range`" crash. Proposed static parity via models.py field-set ⊇. Static parity artifact NOT yet produced — deferred to Phase 05 execution. |
| CK-013 | YES | `git diff --stat ce87eae..HEAD -- src/consensus/` is **empty** — zero Python files changed. CAVEAT.md explicitly characterizes the Bravo crash as pre-existing at ce87eae. |

### Important (CK-014..CK-019, CK-024 — principle)

| ID | Answer | Evidence |
|----|--------|----------|
| CK-014 | YES | `hooks/hooks.json` declares one SubagentStop matcher `*` with single `gate-check.sh --advisory` command, timeout 10s. No drive-by hooks. |
| CK-015 | YES | All 4 references, all 4 scripts, the single example — every one cited at least once in SKILL.md (verified via grep pass in prior turn). |
| CK-016 | YES | All 8 required evidence files > 0 bytes (sizes 14B to 2502B). |
| CK-017 | YES | `baseline/CAVEAT.md` explicitly explains why runtime manifest couldn't be captured (Bravo crash). |
| CK-018 | YES | Schema `pipeline.phases.default == ["explore","audit","fix","verify"]` — exact order. |
| CK-019 | YES | All 5 command files have `description:` in frontmatter; `consensus-run` + `consensus-validate` additionally have `argument-hint`. |
| CK-024 | **NO** | No explicit smoke-test path documented. `/consensus-validate --phase explore` IS cheap (1 phase, 1 gate) but not called out as a canary in SKILL.md or commands/*.md. **Cheap remediation available.** |

### Pitfall (CK-020..CK-023 — YES = anti-pattern except noted)

| ID | Answer | Evidence |
|----|--------|----------|
| CK-020 | NO (good) | `grep -Ec 'alpha\|bravo' agents/lead.md` → 0; `grep -Ec 'lead\|bravo' agents/alpha.md` → 0; `grep -Ec 'lead\|alpha' agents/bravo.md` → 0. Zero cross-references. |
| CK-021 | UNDOCUMENTED | No explicit collision-avoidance clause re: concurrent plugin+pipx writes to `.consensus/evidence/`. Target-scoped paths (`$TARGET/.consensus/evidence/$PHASE/$ROLE/`) make simultaneous same-target same-phase same-role collisions the only risk — low probability but undocumented. **Cheap remediation: add concurrency note to SKILL.md.** |
| CK-022 | YES (pitfall) | `jq '.dependencies'` on plugin.json returns `{}`; no declared dep on claude CLI, bash, or jq. All are system-level assumptions. **Cheap remediation: add `requires` section or document in plugin.json description.** |
| CK-023 | N/A | Meta-judge CK-023 asked "baseline against c61e9e9" but the plan's NN-2 invariant anchors baseline at ce87eae (the pre-plugin-conversion commit). Captured-against-ce87eae is CORRECT per plan; meta-judge wording was ambiguous. Reading as N/A. |

---

## Rubric Scores

### 1. Pre-Validation Sufficiency (weight 0.22) → **3/5**

All four required pre-validations present, non-empty, demonstrate their claims, and tied to HEAD c61e9e9 (baseline anchored at ce87eae by design). Evidence artifacts 14B–2502B; every claim cites a specific log file or jq assertion. Not a 4 because (a) no redundant validation for config parity, (b) no cheap smoke-test canary (CK-024 fail), (c) no scripted re-runnable baseline check.

**Citations:** `e2e-evidence/vg3.2-plugin-validator-verdict.md`, `vg2.SCHEMA-pydantic.log`, `vg2.CFG-drift-diff.log` + `schema-validation.log`, `baseline/python-signatures.txt` + `python-sha256.txt` + `CAVEAT.md`.

### 2. Deviation Transparency (weight 0.22) → **3/5**

DEV-1, DEV-2, DEV-3 each named, caused, scoped, and mitigated in the reflexion report (prior turn) + CAVEAT.md. Not a 4 because (a) no explicit Phase-04 failure-scenario analysis per deviation, (b) DEV-3 static-parity mitigation is proposed but artifact not yet produced.

**Citations:** prior-turn reflexion report `## Required next step` section; `e2e-evidence/baseline/CAVEAT.md` §Root cause and §Impact on later gates.

### 3. NN-2 Invariance Proof (weight 0.22) → **3/5**

Baseline + diff artifact both demonstrate zero Python signature drift. `git diff --stat ce87eae..HEAD -- src/consensus/` is empty. `python-sha256.txt` provides cryptographic anchors. Not a 4 because signature extraction is text-grep (`grep -nE '^(def|class)'`) not AST-based, and not re-runnable via a committed script.

**Citations:** `e2e-evidence/baseline/python-signatures.txt` (28 lines), `python-sha256.txt` (8 hashes), `git diff --stat ce87eae..HEAD -- src/consensus/` output (empty).

### 4. Dogfood Target Validity (weight 0.12) → **3/5**

Bugs live at exact documented lines (109, 118, 141 — verified). `.fixed` companion exists. VG-4.2 detector pattern (`ChatViewModel` + `+=` + `:\d+`) matches sample. Not a 4 because `.fixed` diff scope is 71 lines (mostly comment cleanup, not scope creep in the fix) — fails CK-009's literal "only at three bug sites" criteria.

**Citations:** `sed -n '109p;118p;141p' ChatViewModel.swift` output; `diff broken.swift .fixed` shows 71 diff lines.

### 5. Agent Independence Integrity (weight 0.12) → **4/5**

Specific INDEPENDENCE REQUIREMENT blocks in all three agent files with role-specific peer-blindness phrasing ("You have NO visibility into what Alpha or Bravo found."). Zero cross-agent references in any prompt body (grep count 0). Evidence-directory paths are role-partitioned (`.consensus/evidence/$PHASE/{lead,alpha,bravo}/`), structurally preventing cross-reading at the filesystem level. This meets score-4 rubric. Not a 5 because no pre-synthesis lock file / dispatcher-ordering guarantee.

**Citations:** `agents/lead.md`, `alpha.md`, `bravo.md` INDEPENDENCE blocks; cross-reference grep count = 0 across all three; `skills/consensus-pipeline/references/evidence-schema.md` path spec.

### 6. Failure-Mode Separability (weight 0.10) → **2/5**

Plugin-vs-math-vs-sample bisection strategy not explicitly documented. Evidence directories partition by phase/role but no narrative says "if Phase 04 fails in way X, check artifact Y". Post-mortem would require human intuition — fix-forward budget unbounded.

**Citations:** Absence of "diagnostic paths" section in any reference/example file; no explicit bisection protocol.

---

## Weighted Score

| Dimension | Score | Weight | Weighted |
|-----------|-------|--------|----------|
| Pre-Validation Sufficiency | 3 | 0.22 | 0.66 |
| Deviation Transparency | 3 | 0.22 | 0.66 |
| NN-2 Invariance Proof | 3 | 0.22 | 0.66 |
| Dogfood Target Validity | 3 | 0.12 | 0.36 |
| Agent Independence Integrity | 4 | 0.12 | 0.48 |
| Failure-Mode Separability | 2 | 0.10 | 0.20 |
| **Total** | | **1.00** | **3.02 / 5.0** |

## Gates

- **Essential gate**: CK-009 fails on literal interpretation. Strict reading triggers essential-gate fail, capping decision at GO WITH REMEDIATION.
- **Pitfall gate**: CK-022 (undeclared runtime deps) is an unmitigated pitfall YES. Cheap mitigation exists.

## Decision Logic

- GO requires ≥ 3.5 weighted AND zero essential NO AND zero unmitigated pitfall. Weighted is 3.02 (fail threshold) AND one essential NO AND one pitfall YES. → **NOT GO**.
- GO WITH REMEDIATION requires ≥ 2.8 AND cheap fixes available. Weighted 3.02 ≥ 2.8 ✓; CK-009 and CK-022 both have cheap fixes. → **GO WITH REMEDIATION**.
- NO-GO would require < 2.8 OR no cheap-fix path — neither holds.

## Verdict

**GO WITH REMEDIATION**

Rationale: Structurally APPROVED plugin with real, cited pre-validation evidence and a live broken dogfood target. The three disclosed deviations (DEV-1 NN-6 split, DEV-2 variable substitution, DEV-3 static-parity shift) each have named root causes and mitigation paths. Zero signature drift against the ce87eae baseline confirms NN-2 holds. Three cheap gaps hold back a full GO: the `.fixed` sample is a full-file rewrite rather than a minimal 3-line patch (CK-009 literal fail); no smoke-test canary is documented (CK-024); plugin.json doesn't declare its runtime deps (CK-022). Each is a file edit measured in minutes, not a re-implementation. Burning ~30 Phase-04 completions against the current state would probably succeed, but spending 15 minutes on the three remediations first preserves budget and tightens the evidence chain.

## Required Remediations (all cheap, no LLM spend)

1. **CK-009 — minimal .fixed sample**: Rewrite `examples/streaming-audit/ChatViewModel.swift.fixed` to differ from broken.swift ONLY at lines 109, 118, 141 (change `+=` to `=` at 109/118; remove `lastProcessedMessageIndex = 0` at 141 or move it outside the streaming loop). Target diff: 3–6 lines. Preserves bug-explaining header comments.

2. **CK-024 — smoke-test canary documented**: Add a section to `commands/consensus-validate.md` (or a new `## Smoke Test` section in SKILL.md) explaining that `/consensus-validate --phase explore --target <TGT>` runs a single gate with 3 agents (~3 completions) as a cheap pre-flight before the full `/consensus-run` ~30-completion burn.

3. **CK-022 — declare runtime deps**: Add a short `description` suffix or dedicated field in `.claude-plugin/plugin.json` listing required system tools: `claude`, `bash`, `jq`. Alternatively author `plugin-dev` `requires` block per plugin-validator conventions.

4. **Optional (score-4 moves)**: Author `skills/consensus-pipeline/references/diagnostics.md` with plugin-vs-math-vs-sample bisection narrative — unblocks Failure-Mode Separability 2→3 move for future runs.

## Debate Triggers (what would change each score)

- **Pre-Validation Sufficiency 3→4**: Committed smoke-test path + a second independent config-parity method (e.g. jsonschema CLI validation script).
- **Deviation Transparency 3→4**: Per-deviation "what Phase-04 failure would reveal this is worse than thought" analysis.
- **NN-2 Invariance Proof 3→4**: AST-based signature extractor + committed check script.
- **Dogfood Target Validity 3→4**: Minimal-patch .fixed (3-6 diff lines) + committed detector-pattern grep evidence.
- **Agent Independence Integrity 4→5**: Pre-synthesis lock file in gate-check.sh or dispatcher-ordering guarantee.
- **Failure-Mode Separability 2→3**: Dedicated diagnostics reference file with three failure-class narratives.

## Unresolved Questions

- CK-023 meta-judge wording ambiguity: did meta-judge intend "baseline captured at c61e9e9 tree state" (which would be a mis-specification against NN-2) or "baseline targets ce87eae as the anchor for proving c61e9e9 has no drift" (which is what we have)? Scoring as N/A; request user confirmation.
- Should the `.fixed` minimal-patch remediation also preserve the bug-explaining comment in the ORIGINAL broken file (which currently explicitly names both bugs in the header)? This gives Alpha/Lead/Bravo a hint. Two schools: (a) keep hints — faster dogfood, catches the calibration of agents not the sample; (b) remove hints — tests whether agents find bugs without scaffolding. Default: (a) because Phase 04 budget protection > pedagogical purity.
- Was meta-judge's 0.22 weight each on Pre-Validation/Deviation/NN-2 (66% of total) intentionally triple-weighted? If the user intended a more dogfood-target-heavy rubric, different scoring.
