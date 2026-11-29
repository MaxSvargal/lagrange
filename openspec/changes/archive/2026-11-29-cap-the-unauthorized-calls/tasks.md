## 1. Count

- [x] 1.1 Add the source rule `unauthorized_calls` and `ops/baselines/unauthorized_calls.ceiling` at today's counts, and list the file as a keyed ceiling in `.gatehouse.exs`. Verify: `mix test test/gates/unauthorized_calls_test.exs` in `ops` grades platform/FR-341/S1 and S2. Oracle: a new `authorize?: false` in a package at its row fails with its line. {tokens: 40000}
  Decided 2026-11-26: the rows are the counts on this branch's main; `lagrange_engine` is 238, one more than the lane counted at its base.
  Fault-injection: ops/lib/gates/source_rules/unauthorized_calls.ex -- `count > row` became `count > row + 1`
  Caught-by: ops/test/gates/unauthorized_calls_test.exs -- "a new unauthorized call fails with its line"
  Result: 4 passed; with the fault 2/4. `mix gatehouse.step source_rules` passes on the tree with the ceiling.

## 2. Gates

- [x] 2.1 Run `mix openspec.check`. Verify it reports nothing about this change. {no-behavior: gate runs}
  Result: `MIX_ENV=test mix openspec.check` exit 0 on the lane at 2026-11-26; none of its warnings names this change, and `mix gatehouse.openspec.ids` reports 0 collisions.
