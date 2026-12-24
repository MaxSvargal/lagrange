## 1. One status

- [ ] 1.1 Write `gates/FR-086/S1` to `S3` first in `packages/gatehouse/test/gatehouse/heavy_status_waits_test.exs` (a held slot by an OS process, a waiting run, an Arrival ticket, a dead pid); S1 and S2 are red on the base, whose status lists heavy tickets only. Then read the slot waiters and the Arrival tickets in `packages/gatehouse/lib/mix/tasks/gatehouse.heavy.ex` (design D1). Verify the new file, `gate_slot_test.exs` and `heavy_hold_bound_test.exs` pass. {tokens: 20000} {tier: standard}
  Fault-injection: packages/gatehouse/lib/mix/tasks/gatehouse.heavy.ex -- the slot waiters not read
  Caught-by: packages/gatehouse/test/gatehouse/heavy_status_waits_test.exs -- "gates/FR-086/S1 a slot waiter is listed"
  Fault-injection: packages/gatehouse/lib/mix/tasks/gatehouse.heavy.ex -- a dead pid's ticket listed as waiting
  Caught-by: packages/gatehouse/test/gatehouse/heavy_status_waits_test.exs -- "gates/FR-086/S3 a dead waiter is named stale"

## 2. Gates

- [ ] 2.1 Run the lane gate on the check host, `mix gatehouse.openspec.check` and `openspec validate settle-one-seat-admission-against-the-built-gate-queues --strict`. Verify each exits 0. {after: 1.1} {no-behavior: gate runs; no logic} {tokens: 8000} {tier: standard}
