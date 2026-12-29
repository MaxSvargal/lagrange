Approved by the operator on 2026-11-25 ("apply all the optimizations", answering the tests-research-1126 findings).

## 1. The guest

- [x] 1.1 Write `testing/FR-1512/S1` to `S3` first in `packages/gatehouse/test/gatehouse/heavy_run/idle_guest_test.exs` with a seat directory and a fake holder record; S1 red on the base. Then publish the board state with the seat record (design D1) and admit one guest (D2, D3). Verify S1 to S3 and the existing `heavy_run` tests. Oracle: a bound counted on running lanes alone admits a guest beside a holder with waiting lanes and fails S2. {tokens: 45000}
  Verified: `idle_guest_test.exs` 15 passed with S1 to S3; S1 went red with guest admission turned off (the base run of the first draft timed out while compiling); `heavy_run_test.exs`, the `heavy_run/` files, the order, turns, disk, seat-holder and host-seat tests green at load 50 to 70. `heavy_abandon_test.exs` `testing/FR-1410/S2` is red on the base too at that load. A guest needs a free host seat under `GATEHOUSE_HOST_HEAVY_RUNS` (`testing/FR-1231`), a guest whose holder ended counts as a run (`testing/FR-935`), and only a queued run becomes a guest.
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/board.ex -- dropped the waiting-lane condition in `idle?/2`, leaving the bound on running lanes
  Caught-by: packages/gatehouse/test/gatehouse/heavy_run/idle_guest_test.exs -- "a waiting lane" and "a second board of the run holds waiting lanes"

## 2. Measure

- [x] 2.1 {no-behavior: measurement} After 1.1 reaches the check host, read the queue waits of runs queued behind a full Axonn prepush, before and after. Record them with `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 10000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 3. Gates

- [x] 3.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate hand-the-heavy-seat-on-when-a-run-goes-idle --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
