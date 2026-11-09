## 1. Ship

- [x] 1.1 Write `coding-loop/FR-256/S1`..`S3` in `ops/test/land_test.exs` over the land fixture's bare `origin` and `mix` stub, then add `Ops.Ship`, `mix lagrange.ship` and `Ops.Land`'s public helpers. Verify: `(cd ops && MIX_ENV=test mix test test/land_test.exs)` passes, 11 tests.
  Fault-injection: ops/lib/ship.ex -- dropped the ancestor check before the push
  Caught-by: ops/test/land_test.exs -- "ship: main moving after the land stops before the push"

## 2. Lane done

- [x] 2.1 Write `coding-loop/FR-257/S1`, `S2` in `packages/gatehouse_openspec/test/lane_done_test.exs`, then add `Gatehouse.OpenSpec.LaneDone` and `mix gatehouse.lane.done`. Verify: the file passes, 2 tests.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_done.ex -- ignored the merged check
  Caught-by: packages/gatehouse_openspec/test/lane_done_test.exs -- "an unmerged lane is refused with its commits and nothing is removed"

## 3. Lanes table

- [x] 3.1 Write `coding-loop/FR-258/S1` in `ops/test/lane_table_test.exs`, then add `Ops.LaneTable` and `mix lagrange.lanes`. Verify: the file passes, 1 test.
  Fault-injection: ops/lib/lane_table.ex -- dropped the lanes-root filter
  Caught-by: ops/test/lane_table_test.exs -- "each lane worktree is one row; trees outside the lanes root are not"

## 4. Skill and docs

- [x] 4.1 Add the foreground-gate, one-hand-back and worktree rules to the `lagrange-lane-protocol` skill and the command table to `docs/agents/codemap.md`. Verify: `mix openspec.check` passes. {no-behavior: skill and docs text; no logic}

## 5. Gates

- [x] 5.1 Verify `mix precommit` and `mix openspec.check` each exit 0. {no-behavior: gate runs; no logic}
