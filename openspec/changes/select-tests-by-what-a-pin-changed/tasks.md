## 1. Selection (`testing/FR-1494`)

- [ ] 1.1 Write `testing/FR-1494/S1` and `S2` first in `packages/gatehouse/test`, red on the base (everything selected). Then drop `mix.lock` from the default globals, diff the two locks, and map each changed entry to its modules through the dependency's revisions or its app dependents. Oracle: keeping `mix.lock` a global keeps S1 red. {tokens: 60000}
  Verify: `mix test packages/gatehouse/test/gatehouse/tests/lock_selection_test.exs` passes, red on the base.
  Fault-injection: `mix.lock` restored to the globals
  Caught-by: testing/FR-1494/S1

## 2. Gates

- [ ] 2.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000}
