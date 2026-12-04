## Decisions

- **D1. Put the environment in the command text.** `fixed?/3` runs fixes
  through `/bin/sh -c`, so a leading assignment overrides the inherited
  `MIX_ENV`. That needs no new field on `Step` and no special case in
  `gatehouse.fix`. The printed fix is longer, and it works as written.
- **D2. Rejected: a per-step fix environment.** A `fix_env:` field on
  `Step` serves one step today.

## Evidence

- 2026-11-23, Axonn worktree `loop-dotenv-1123`, pin bump to Lagrange
  `efb8f57a1`: `mix fix` ran `mix usage_rules.sync --yes` under
  `MIX_ENV=test` and failed with the task not found;
  `MIX_ENV=dev mix usage_rules.sync --yes` then synced the skill and
  `mix precommit` passed.
