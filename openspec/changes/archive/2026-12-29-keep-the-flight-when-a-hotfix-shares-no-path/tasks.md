## 1. Keep the flight (`coding-loop/FR-1890`)

- [x] 1.1 Write `coding-loop/FR-1890/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_flight_test.exs` over a temporary bare base; S1 is red on the base (the train is requeued). Then add the path-set check, the merge into the flight and the `flight_kept` row. {tokens: 50000}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/land_flight_test.exs` green (check host).
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/land/train.ex:242 -- a shared path is ignored (run 2026-12-29)
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/land_flight_test.exs:70 -- "a shared path requeues though it merges cleanly"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/land/train.ex:286 -- a failed merge is left in place (run 2026-12-29)
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/land_flight_test.exs:97 -- "a conflict of disjoint paths is aborted"
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/land/train.ex:256 -- the land-log row is skipped (run 2026-12-29)
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/land_flight_test.exs:57 -- "a disjoint hotfix keeps the flight"
  The suite ran green (5 passed) on macOS on 2026-12-29, not on the check host. No test caught the first two faults before that day: the shared-path test met a merge conflict first, and no test reached the abort.
  Wired in (orchestrator decision): `mix gatehouse.land.keep OLD NEW --worktree PATH --branch BRANCH --entry NAME=SHA...` runs `Train.keep/4`; `lagrange-trainq` calls it from the base clone where a gate ended with "base moved" or "main moved" (not pipelined), pushes the merged train and gates it again (event `FLIGHT-KEPT`); any failure requeues as before. `TRAINQ_KEEP_FLIGHT=0` keeps the old requeue.

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate keep-the-flight-when-a-hotfix-shares-no-path --strict` and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
  Verified: `mix precommit` ran on 2026-12-29 on tree 7a2f90ce1de6, which holds this change: every step passed or warned but `rule_checks` (two rule lines of `main`, since marked) and `shellcheck` (its binary was not on the PATH), and both passed when run again on tree 035c6baae6d4. On that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions. The lane gate on the check host stopped at `readonly`, silent past 900 s, before its later steps: a full run there moved to task 49.1 of `verify-finished-changes-on-their-hosts`.
