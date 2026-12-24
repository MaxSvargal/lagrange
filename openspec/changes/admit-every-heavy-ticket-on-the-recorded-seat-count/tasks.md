## 1. The recorded seat count

- [ ] 1.1 {no-behavior: a reading; its result edits design.md} On the check host 178, read only, find which door took seat 47047 for the staging prepush `lagrange-gate-c75688f9c455-1795350235` (pid 2754488) and why `Gatehouse.HeavyRun.Bound` (`packages/gatehouse/lib/gatehouse/heavy_run/bound.ex`) did not end it at 180 min. Record it as `MEASURED <date>` in design.md, Measurements, and add a task here if `hold/3` was not the door. {tokens: 10000} {tier: standard}
- [x] 1.2 Write `testing/FR-1526/S1` and `S2` first in `packages/gatehouse/test/gatehouse/heavy_seat_count_test.exs` with a `# protects:` header, using `Gatehouse.HeavyQueueFixture`, a holder of 47047 in its own OS process and a head runner started with `GATEHOUSE_HEAVY_RUNS` unset. S1 is red on the base, where the head waits on 47047. Then add the seat record and its read to `Gatehouse.HeavyRun.Queue` and pass its count to `HeavyRun.admit/1` (design D1). Oracle: reading the record only when the environment names no port still fails S1 if the head's environment names a stale count; a record written by every runner, even one with no count, writes 1 over 2 and fails S1. {tokens: 40000}
  Done: `Tickets.seats/2` writes or reads `seats.json` under the queue lock, the runner scopes `:heavy_runs` to it, `HeavyRun.named_runs/0` and `seats_held/0` are new, and `seats.json` is no ticket. The anchored `testing/FR-1414/S1` line now ends `, 1 of 1 seats held`, as FR-1526 requires.
  Fault-injection: not run (operator mode, no test runs in the lane); the plugin hook ran S1 and S2 once before `waiting/2` polled, both red on a `waiting` line not yet written by a booting runner
  Caught-by: pending the orchestrator's gate run
  Verify: `cd packages/gatehouse && mix test test/gatehouse/heavy_seat_count_test.exs test/gatehouse/heavy_seat_holder_test.exs test/gatehouse/heavy_queue_test.exs test/gatehouse/heavy_order_test.exs` green.

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate admit-every-heavy-ticket-on-the-recorded-seat-count --strict`. Verify each exits 0. {after: 1.2} {tokens: 15000} {tier: standard}
