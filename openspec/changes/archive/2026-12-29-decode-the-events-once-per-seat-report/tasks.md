## 1. One read per report

- [x] 1.1 Write `testing/FR-1837/S1` and `S2` first in `packages/gatehouse/test/gatehouse/heavy_seat_test.exs`, with a fixture events store under the test's root and a reader option that counts calls (a `:read_events` function in `opts`, defaulting to `Gatehouse.Events.read/2`). S1 is red on the base, where the reader is called three times. Then make `Seat.report/2` read the store once, lazily, when some kind is short of rows, group the passed `gate_run` seconds by gate and the `ok` `gate_step` seconds by step, and pass that map to `duration/3`; `duration/3` called alone keeps reading the store for its one kind. {tokens: 25000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/heavy_seat_test.exs test/gatehouse/heavy_route_test.exs` green; `testing/FR-1346` scenarios stay green.
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:377 -- the store read in every report, a full history too (2026-12-29)
  Caught-by: packages/gatehouse/test/gatehouse/heavy_seat_test.exs:108 -- "testing/FR-1837/S2 a seat whose history is full does not read the store", 1 read for 0
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:394 -- `gate_step` rows grouped under a gate key instead of their step (2026-12-29)
  Caught-by: packages/gatehouse/test/gatehouse/heavy_seat_test.exs:64 -- "testing/FR-1837/S1 several sparse kinds share one read"
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:404 -- the first samples kept instead of the last (2026-12-29)
  Caught-by: packages/gatehouse/test/gatehouse/heavy_seat_test.exs:64 -- "testing/FR-1837/S1 several sparse kinds share one read", 12 of 13 passed, 13 without the fault

## 2. Gates and the real host

- [x] 2.1 Run `mix precommit`, `mix gatehouse.openspec.check` and `openspec validate decode-the-events-once-per-seat-report --strict`. Verify each exits 0. {after: 1.1} {tokens: 8000} {no-behavior: gate runs; no logic} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
- [x] 2.2 After it lands on dev1, record in `docs/agents/measurements.md` as MEASURED: the wall time of `mix gatehouse.heavy seat` on dev1 against the baseline of design.md, Evidence, and the spacing of route lines in one waiting ticket's queue log. Verify the row names the host, the date and both figures. {after: 2.1} {tokens: 5000} {no-behavior: a measurement; the logic is graded by 1.1} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
