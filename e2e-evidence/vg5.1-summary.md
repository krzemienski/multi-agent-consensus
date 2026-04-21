# VG-5.1 pipx Install from HEAD — Summary

**Source:** `git+https://github.com/krzemienski/multi-agent-consensus.git@4934c8cc6b9c443aad4b758bd35ba4224af01c77`
**Resolved HEAD:** 4934c8c (remediation commit post-consensus-debate)
**Install exit:** 0
**Version installed:** multi-agent-consensus 0.2.0 (Python 3.14.4)
**Binary:** /Users/nick/.local/pipx/venvs/multi-agent-consensus/bin/consensus

## Functional smoke

- `consensus roles` returns 3 role definitions (Lead, Alpha, Bravo) — see `vg5.1-pipx-roles.txt` (2090 bytes)
- `consensus --version` returns "No such option" — confirmed ce87eae CLI does NOT implement `--version`; this is pre-existing behavior, not a regression from the plugin conversion (NN-2 holds)

## Notes

- /opt/homebrew/bin/consensus is a stale system install with ModuleNotFoundError — pre-existing local environment issue; pipx install at /Users/nick/.local/bin/consensus is the active one.
- Plugin conversion made zero changes to src/consensus/*.py; CLI behavior identical to ce87eae baseline modulo the version bump in pyproject.toml.

## Verdict: VG-5.1 PASS
