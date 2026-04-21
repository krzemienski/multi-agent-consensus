# Baseline Capture Caveat (VG-0.PY)

Date: 2026-04-21
Target SHA: ce87eae2681ea6302678d3171105f96641de5155 (pipx install succeeded: `pipx-install.log`)
CLI version reported: `Version: 0.1.0` (`pipx-version.txt`)

## What was captured successfully

- `python-signatures.txt` — 28 `def` / `class` lines across `src/consensus/*.py` (satisfies NN-2 threshold of ≥ 20)
- `python-sha256.txt` — 8 SHA-256 hashes, one per .py file
- `pipx-roles.txt` — full role catalog output (2090 bytes)
- `pipx-install.log` — install transcript (576 bytes, exit 0)
- `pipx-run.log` — partial run transcript; see CRASH below

## What could NOT be captured

- `pipx-manifest.json` — empty (`{}`) — no manifest written
- `pipx-state.json` — empty (`{}`) — no state written
- `pipx-evidence-tree.txt` — empty — no `.consensus/evidence/` directory created

## Root cause

The pipx-installed consensus CLI at ce87eae crashes during gate evaluation:

```
09:00:39 [ERROR] consensus.gate: Agent bravo failed:
  Replacement index 0 out of range for positional args tuple
```

This is a pre-existing format-string bug in the Python CLI at ce87eae, NOT caused by plugin conversion work. Alpha and Lead subagents were live-running (consuming API budget) when the gate errored and had to be terminated. The CLI at ce87eae cannot produce a complete manifest against any target.

## Impact on later gates

- **VG-5.3 (signature / SHA drift)**: UNAFFECTED — static diff uses the captured `python-signatures.txt` and `python-sha256.txt`.
- **VG-5.2 (manifest parity)**: REPLAN — runtime parity is impossible because the baseline side cannot produce a manifest. Replacement plan:
  - Statically compare field sets of `src/consensus/models.py` (Vote, Verdict, State, Manifest dataclasses) against what the plugin's `merge-votes.sh` / SKILL.md emits.
  - Assertion: plugin manifest must include every field in models.py; `schema_version: 1` is an allowed additive field.
  - Evidence: `vg5.2-models-vs-plugin-parity.log`.
- **Post-ship follow-up (filed)**: ce87eae format-string bug in `consensus/gate.py` Bravo prompt template. Out of scope for v0.2.0 plugin conversion (NN-2 forbids Python signature changes); track for v0.3 hotfix.

## Evidence inventory

```
$ wc -l e2e-evidence/baseline/*
  28 python-signatures.txt
   8 python-sha256.txt
  54 pipx-roles.txt (2090 bytes)
  12 pipx-run.log
   5 pipx-install.log
   1 pipx-version.txt
   0 pipx-evidence-tree.txt  (intentionally empty — see CRASH above)
```
