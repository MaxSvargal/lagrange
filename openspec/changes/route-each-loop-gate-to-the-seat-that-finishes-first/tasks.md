## 1. The route

- [x] 1.1 Write `coding-loop/FR-723/S1`, `S2`, `S3`, `S4` and `S5` first in `packages/lagrange_loop/test/lagrange/loop/gate_route_test.exs`. Use stubbed `ssh` reports through `GATEHOUSE_HEAVY_SEATS`, a `GATEHOUSE_LOADAVG` file and a remote command script. S1, S3 and S4 are red on the base, which always runs the local gate. Then add `Lagrange.Loop.Gate.Route` (design D2) and the remote run with its fallback, log and verdict (design D1, D3, D4) to `Lagrange.Loop.Gate.check/4`. Oracle: a route that ignores the over-ceiling fallback passes S2 and S5 and fails S1. {tokens: 70000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/gate_route_test.exs test/lagrange/loop/gate_remote_test.exs test/lagrange/loop/gate_check_test.exs test/lagrange/loop/gate_log_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gate/route.ex -- `fallback/5` returns the local decision as it came, with no over-ceiling fallback
  Caught-by: coding-loop/FR-723/S1 (the remote command never runs; S3, S4 and S6 fail too)
- [x] 1.2 After 1.1, write `coding-loop/FR-723/S6` first in the same file. It is red while a local precommit records nothing. Then record a local precommit's seconds as `mix precommit` under the queue lock (design D4). Oracle: recording a remote run's seconds too makes S1's local duration the remote one. {tokens: 20000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/gate_route_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gate.ex -- a started remote run also appends its seconds to the seat history
  Caught-by: coding-loop/FR-723/S6 (the history holds two `mix precommit` rows)

## 2. Gates

- [ ] 2.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate route-each-loop-gate-to-the-seat-that-finishes-first --strict`, then a prepush on the check host on the current main. Verify each exits 0. {tokens: 15000} {no-behavior: gate runs; no logic} {tier: standard}

## 3. Real hosts

- [ ] 3.1 {person: person/001-raise-the-resher-pin-and-restart-its-loop.md} After 2.1 lands, raise a product's pin of Lagrange past this change, restart its loop on dev1, and record MEASURED in `docs/agents/measurements.md`: one task gate's route line, its seat, and its wall time. Verify the row names the seat the route line chose. {no-behavior: a measurement; the logic is graded by 1.1 and 1.2} {tokens: 10000} {tier: standard}
