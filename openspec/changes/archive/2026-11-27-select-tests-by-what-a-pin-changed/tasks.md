## 1. Selection (`testing/FR-1494`)

- [x] 1.1 Write `testing/FR-1494/S1` and `S2` first in `packages/gatehouse/test`, red on the base (everything selected). Then drop `mix.lock` from the default globals, diff the two locks, and map each changed entry to its modules through the dependency's revisions or its app dependents. Oracle: keeping `mix.lock` a global keeps S1 red. {tokens: 60000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/lock_selection_test.exs` 4 passed; 0/4 on the base (every test selected, cause `mix.lock`).
  Fault-injection: `mix.lock` restored to the globals of the affected run (`Closure.affected_in/3` stops splitting lock paths off the changed files)
  Caught-by: testing/FR-1494/S1, testing/FR-1494/S2 (all 4 red)
  Decision: the root `mix.lock` stays in every key (`Settings.keyed?/2`), so a recorded pass still ends with a pin bump (`testing/FR-003`); a product's own `globals: ["mix.lock"]` no longer makes it a global.

## 2. Gates

- [x] 2.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000}
  Verify: `mix precommit` exit 0 (warnings only, none from this change); `mix openspec.check` exit 0 (warnings in other changes); `openspec validate select-tests-by-what-a-pin-changed --strict` valid.
