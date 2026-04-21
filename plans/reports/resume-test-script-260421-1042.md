# VG-4.4 Resume-Test Script (STAGED — not yet executed)

Pre-staged command sequence for the Phase 04 resume test. Fires after verify-gate completion.

## Precondition check (before run)

```bash
cd /Users/nick/Desktop/blog-series/multi-agent-consensus
# Fresh start — wipe .consensus in the target
rm -rf examples/streaming-audit/.consensus
# Restore broken Swift (for fresh fix cycle)
git checkout HEAD -- examples/streaming-audit/ChatViewModel.swift
# Confirm bugs are live
grep -nE '^[^/]*\.text\s*\+=' examples/streaming-audit/ChatViewModel.swift
grep -nE '^[^/]*lastProcessedMessageIndex\s*=\s*0' examples/streaming-audit/ChatViewModel.swift
```

## Phase A — Start /consensus-run, let audit gate-1 fail, interrupt mid-pipeline

```bash
echo "resume_phase_a_start_utc=$(date -u +%FT%TZ)" >> e2e-evidence/dogfood/cost-ledger.txt
START_A=$(date -u +%s)

# Use timeout to kill after audit gate-1 completes (FAIL) but before verify starts
timeout --preserve-status --kill-after=5 180s claude -p --output-format json --max-turns 30 \
  "Use /consensus-run --target ./examples/streaming-audit --phases audit,verify. When Alpha returns FAIL on audit gate-1, output the current .consensus/state.json content and STOP (do not apply fix, do not re-run gate). Respond with 'PAUSE_FOR_RESUME_TEST'." \
  > e2e-evidence/dogfood/resume-phase-a.json 2>&1 || true

END_A=$(date -u +%s)
echo "resume_phase_a_wall=$((END_A-START_A))" >> e2e-evidence/dogfood/cost-ledger.txt
echo "resume_phase_a_completions=3" >> e2e-evidence/dogfood/cost-ledger.txt

# Snapshot mid-run state
cp examples/streaming-audit/.consensus/state.json e2e-evidence/dogfood/resume-state-interrupted.json 2>/dev/null || echo '{"note":"no state.json mid-run"}' > e2e-evidence/dogfood/resume-state-interrupted.json
jq '.' e2e-evidence/dogfood/resume-state-interrupted.json | head -30
```

## Phase B — Apply fix, resume via --resume

```bash
cp examples/streaming-audit/ChatViewModel.swift.fixed examples/streaming-audit/ChatViewModel.swift
echo "fix applied"

echo "resume_phase_b_start_utc=$(date -u +%FT%TZ)" >> e2e-evidence/dogfood/cost-ledger.txt
START_B=$(date -u +%s)

claude -p --output-format json --max-turns 30 \
  "Use /consensus-run --target ./examples/streaming-audit --phases audit,verify --resume. The broken ChatViewModel.swift has been replaced with the fixed version. Continue the pipeline from where it was interrupted. Report the final state.json." \
  > e2e-evidence/dogfood/resume-phase-b.json 2>&1

END_B=$(date -u +%s)
echo "resume_phase_b_wall=$((END_B-START_B))" >> e2e-evidence/dogfood/cost-ledger.txt
echo "resume_phase_b_completions=6" >> e2e-evidence/dogfood/cost-ledger.txt

cp examples/streaming-audit/.consensus/state.json e2e-evidence/dogfood/resume-state-final.json
jq '.' e2e-evidence/dogfood/resume-state-final.json | head -40
```

## Pass criteria

1. `resume-state-interrupted.json` has top-level keys `target_path`, `phases`, `current_phase_index`, `started_at` — proving state was persisted mid-run.
2. `resume-state-final.json` has `completed_at != null` OR `status == complete` — proving resume completed the pipeline.
3. Final state has evidence at distinct gate numbers: audit/gate-1 (FAIL pre-fix) + audit/gate-2 (PASS post-fix) + verify/gate-1 (PASS) — DEV-4 gate-numbering satisfied via /consensus-run path.
4. `schema_version: 1` present on final state.json (NN-6).

## Budget estimate

- Phase A: 3 completions (audit gate-1 parallel dispatch, no fix cycle)
- Phase B: 6 completions (audit gate-2 post-fix + verify gate-1)
- **Total: 9 completions**
- Session total after resume test: canary 3 + audit-gate2 3 + verify {pending} + resume 9 = {pending+15} — well under 30-budget cap.

## If resume test fails

- If Phase A doesn't produce state.json: `/consensus-run` skill isn't persisting state on abort. Verify `gate-check.sh` writes state between phases.
- If Phase B re-runs audit from scratch (both gates in audit): state.json's `current_phase_index` not being read on resume. Check skill's `--resume` handling.
- If verify runs but audit-gate-1 FAIL evidence was clobbered: fix-cycle semantics don't preserve pre-fix evidence. Intended but note in DEV-4.
