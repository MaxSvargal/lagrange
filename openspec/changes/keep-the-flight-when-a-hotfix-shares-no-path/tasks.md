## 1. Keep the flight (`coding-loop/FR-1890`)

- [x] 1.1 Write `coding-loop/FR-1890/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_flight_test.exs` over a temporary bare base; S1 is red on the base (the train is requeued). Then add the path-set check, the merge into the flight and the `flight_kept` row. {tokens: 50000}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/land_flight_test.exs` green (check host).
  Fault-injection: ignore a shared path (caught by S2); leave a failed merge in place (caught by S3); skip the land-log row (caught by S1).
  Caught-by: `coding-loop/FR-1890/S1` to `S3`.
  Not run in this lane (operator mode): the orchestrator runs the suite.
  Wired in (orchestrator decision): `mix gatehouse.land.keep OLD NEW --worktree PATH --branch BRANCH --entry NAME=SHA...` runs `Train.keep/4`; `lagrange-trainq` calls it from the base clone where a gate ended with "base moved" or "main moved" (not pipelined), pushes the merged train and gates it again (event `FLIGHT-KEPT`); any failure requeues as before. `TRAINQ_KEEP_FLIGHT=0` keeps the old requeue.

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate keep-the-flight-when-a-hotfix-shares-no-path --strict` and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
