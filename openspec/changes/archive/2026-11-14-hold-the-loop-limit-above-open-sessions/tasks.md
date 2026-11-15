## 1. The limit never below the open sessions (`deployment/FR-379`)

- [x] 1.1 Write `deployment/FR-379/S1` and `S2` first in
  `packages/lagrange_host/test/loop_host_roles_test.exs` and
  `deployment/FR-379/S3` in `packages/lagrange_host/test/loop_connections_test.exs`;
  red on `main`, where the limit is 88 with 240 sessions open. Then add
  the live count and the larger limit to `loop_roles.yml` and
  `transition_limit/3` and `budget/2` to `LoopConnections`, by design
  D1 to D3. Verify: both test files pass with `--include local_play`.
  Fault-injection: `loop_roles.yml` sets `conn_limit` from the computed figure, not the larger one; with 240 sessions open the limit stayed 88, 5 of 6 role tests passed.
  Caught-by: `packages/lagrange_host/test/loop_host_roles_test.exs`
  (`deployment/FR-379/S1`).

## 2. Close

- [x] 2.1 Run `mix precommit`, `openspec validate
  hold-the-loop-limit-above-open-sessions --strict`, `mix
  gatehouse.openspec.ids` and `mix gatehouse.openspec.check`. Done when
  all are green.
  {no-behavior: a gate run}
