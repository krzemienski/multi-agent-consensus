# Phase 06 Prep — Site + README Diff Drafts (NO EXECUTION)

Per user choice: "Fully autonomous through Phase 05, stop before docs/deploy." This document captures the file-level changes Phase 06 will need, so when user greenlights docs/deploy, changes apply in one shot.

## Status snapshot (2026-04-21)

| Artifact | State | Action needed |
|---|---|---|
| `README.md` (MAC repo) | 85% plugin-first already | 2 cosmetic edits |
| `site/src/lib/products.ts` (site submodule) | Stale — says "plugin in flight, ships next week" | Rewrite MAC entry |
| `.claude-plugin/marketplace.json` | Correct | — |
| `CHANGELOG.md` | v0.2.0 entry exists | — |
| `pyproject.toml` | v0.2.0 | — |
| Git tag `v0.2.0` | Not yet created | Tag + push at merge time |
| Vercel deploy of site | Not yet triggered | `pnpm build && vercel --prod` |

## Draft 1: `README.md` tweaks (MAC repo)

Current README already has:
- "Two distribution channels. Pick one" table with plugin primary
- `claude plugin marketplace add` + `claude plugin install` CTAs
- Uninstall section for both channels
- Dev-mode `--plugin-dir` instructions

Cosmetic gaps:

1. Line 95 references `Line 926 of ChatViewModel.swift` — this is historical prose about the original bug; no change needed.
2. Line 48-50 dev-mode snippet uses `--plugin-dir ./multi-agent-consensus` — this is correct plugin-dir invocation.

**Action:** no README edits required for Phase 06. Current state already meets VG-6.1.

## Draft 2: `site/src/lib/products.ts` MAC entry rewrite

Current entry at `site/src/lib/products.ts:64-105` (rough) has:

```ts
{
  slug: "multi-agent-consensus",
  category: "hybrid-cli-sdk",
  status: "beta",
  version: "v0.1.0",
  commitSha: "ce87eae2681ea6302678d3171105f96641de5155",
  features: [
    { title: "Python CLI now · Claude Code plugin in flight",
      desc: "...plugin conversion (claude plugin add krzemienski/multi-agent-consensus) is tri-model-reviewed and ships next week..." },
  ],
  codeExample: `# install via pipx\npipx install git+https://github.com/krzemienski/multi-agent-consensus.git\n...`,
  installSteps: [
    "pipx install git+https://github.com/krzemienski/multi-agent-consensus.git",
    ...
  ]
}
```

**Required changes for Phase 06 deploy:**

- `category: "hybrid-cli-sdk"` → `category: "plugin"` (matches ValidationForge pattern)
- `version: "v0.1.0"` → `version: "v0.2.0"`
- `commitSha: "ce87eae..."` → commitSha of the v0.2.0 tag (captured after merge)
- Remove the "plugin in flight · ships next week" feature entry
- Add features: plugin install, native CC integration, marketplace-of-one
- Rewrite `codeExample` to plugin-first:
  ```
  # install as Claude Code plugin
  claude plugin marketplace add krzemienski/multi-agent-consensus
  claude plugin install multi-agent-consensus@multi-agent-consensus

  # run the canary (3 completions)
  /consensus-validate --phase audit --target ./my-project

  # run the full pipeline (24-30 completions)
  /consensus-run --target ./my-project --phases audit,verify
  ```
- Rewrite `installSteps` to:
  1. `claude plugin marketplace add krzemienski/multi-agent-consensus`
  2. `claude plugin install multi-agent-consensus@multi-agent-consensus`
  3. `/consensus-validate --phase audit --target <TARGET>` (canary)
  4. `/consensus-run --target <TARGET> --phases audit,verify` (full)
- Keep the NOTE comment at lines 58-65 as historical context, but update the forward-looking text to past tense.

## Phase 06 execution checklist (when user greenlights)

- [ ] Apply the two pyproject/CHANGELOG diffs if any further bumps needed (current 0.2.0 still accurate after remediations commit `4934c8c`)
- [ ] Rewrite `site/src/lib/products.ts` MAC entry per Draft 2 above
- [ ] In `site/`: `pnpm build` + `vercel --prod --yes`
- [ ] Verify live URL: `curl https://withagents.dev/products/multi-agent-consensus | grep 'claude plugin'`
- [ ] In MAC repo: `git merge --no-ff mac-plugin-conversion` into master
- [ ] `git tag -a v0.2.0` with release notes
- [ ] `git push origin master --tags`
- [ ] Post-ship cold install smoke: wipe plugin cache, `claude plugin marketplace add krzemienski/multi-agent-consensus`, confirm 5 commands appear
- [ ] Run `/consensus-validate --phase audit --target examples/streaming-audit` against the installed-from-main plugin as a live confirmation

## Unresolved questions

1. `site/` is a git submodule — does MAC's v0.2.0 tag want the site submodule bumped synchronously, or are site deploys decoupled? Current branch layout suggests decoupled (site has its own remote).
2. The stale NOTE comment at products.ts:58 references `plans/260420-1317-mac-plugin-conversion/plan.md`. That plan is the source for this work. When plan work ships, should the NOTE be removed (ship-state) or rewritten to link to a final verdict doc (audit trail)?
3. Blog post for "Multi-Agent Consensus" / "Three-Agent Gates" — the series references this pattern. Is the blog post already live (link in pipeline) or does it also need update for v0.2.0 plugin install CTA?
