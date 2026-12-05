## 1. Record a routed precommit green

- [x] 1.1 Write `coding-loop/FR-968/S1` and `S2` first in `packages/gatehouse/test/gatehouse/heavy_route_test.exs` over the fake seat of `overload_refused_test.exs` (a `PATH` stub for `ssh`); S1 is red on the base. Then record the verdict in `Gatehouse.HeavyRun.Remote.run/2` and `attached/6` for `precommit` as for `prepush`. Oracle: a recorder that skips the tree compare passes S1 and fails S2. Fault-injection plan: compare the bundle's base tree instead of HEAD's (caught by S2), record on exit 75 (caught by a third case, exit 75 records nothing). {tokens: 40000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/heavy_route_test.exs test/gatehouse/overload_refused_test.exs` green, S1 red on the base.
  Fault-injection: not run (operator mode, no tests on the lane host) / Caught-by: pending the orchestrator's gate run

## 2. Gates

- [x] 2.1 Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate accept-a-lane-gate-green-at-the-lane-push --strict`, then one 178 lane gate. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
