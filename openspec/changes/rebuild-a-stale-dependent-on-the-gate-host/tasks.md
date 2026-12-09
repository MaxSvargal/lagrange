## 1. Cause

- [ ] 1.1 Reproduce on a scratch clone: build `ops` at the tree before the struct change, check out the tree after it, run `mix compile --warnings-as-errors` in `ops`; oracle: the warning appears, or the record says it does not and names the stale input instead

## 2. Fix

- [ ] 2.1 Remove or rebuild the stale dependency build in the clone's prepare step; oracle: `testing/FR-1836/S1` on a scratch clone
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/heavy_stale_build_test.exs` green, placing `testing/FR-1836/S1`.

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `mix openspec.check`; oracle: both exit 0
