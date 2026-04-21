# Changelog

All notable changes to multi-agent-consensus. This project follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) conventions.

## [0.2.0] — 2026-04-21

### Added

- **Claude Code plugin distribution.** MAC now ships as a CC plugin in
  addition to the Python CLI. Install via
  `claude plugin marketplace add krzemienski/multi-agent-consensus` then
  `claude plugin install multi-agent-consensus@multi-agent-consensus`.
- `.claude-plugin/plugin.json` and `.claude-plugin/marketplace.json` — plugin
  manifest + marketplace-of-one.
- `agents/{lead,alpha,bravo}.md` — three CC subagents ported verbatim from
  `src/consensus/roles.py`. Task-tool invocation primary, CLI subprocess
  fallback retained.
- `skills/consensus-pipeline/` — skill orchestrating the 3-agent phase pipeline
  with four reference docs (`gate-evaluation`, `evidence-schema`,
  `phase-prompts`, `role-invocation`) and a dogfood walkthrough example.
- `skills/consensus-pipeline/scripts/` — `init-evidence-dir.sh`,
  `merge-votes.sh`, `gate-check.sh` (dual-mode authoritative + `--advisory`),
  `run-agent-cli.sh`.
- `hooks/hooks.json` — `SubagentStop` advisory hook that surfaces closed-gate
  state during fix cycles.
- `commands/consensus-{run,validate,roles,report,show-config}.md` — five
  slash commands wrapping the skill.
- `examples/streaming-audit/ChatViewModel.swift` + `.swift.fixed` — broken-by-
  design Swift sample (the historical `+= vs =` bug + index-reset bug) used
  for the end-to-end dogfood gate. README includes "How to Validate".
- `schema_version: 1` field on gate verdicts for forward compatibility with
  future plugin revisions; Python CLI ignores unknown fields.

### Changed

- `README.md` — Install section rewritten as a two-column table (plugin
  primary, pipx secondary). Dev-mode invocation and uninstall documented.

### Fixed

- **No Python source changes.** `src/consensus/*.py` is untouched at
  `ce87eae`; both distribution channels share the same role definitions, gate
  logic, and evidence schema. Verified by `VG-12` Python-CLI regression
  (plugin roles output diffs clean against the ce87eae baseline).

### Notes

- The `claude plugin add <repo>` install form referenced in earlier plan docs
  does not exist in CC v2.1.116. Use the marketplace-of-one flow above.
- Two incidental Python bugs discovered during Phase 01 agent review
  (`models.py:265-270` fix-cycle triangular-sum overcount; `gate.py:153`
  silent `evidence_paths` drop) are deferred to v0.3.0 — not blockers for
  plugin distribution.

## [0.1.0] — 2026-02-26

Initial Python CLI release. Lead/Alpha/Bravo roles, unanimous-vote gates,
evidence persistence at `.consensus/evidence/`, four-phase default pipeline
(explore, audit, fix, verify), `pipx install` distribution.
