## 1. The slots (`testing/FR-1602`)

- [x] 1.1 Write `testing/FR-1602/S1` to `S4` first in `packages/gatehouse/test/gatehouse/machine_slots_memory_test.exs`, with a scoped `:machine_inputs` reader standing in for the schedulers, free memory, reserve and cost; S1, S3 and S4 are red on the base, which counts the schedulers alone and has no `machine_cap/0`. Then size the slots in `Gatehouse.HeavyRun.machine_cap/0`, keep the turn span in `slot_span/0`, add the short-memory wait to `slot/2`, and name the bound in the plan line of `Gatehouse.Tests.Lanes.affected_lanes/4` (design D1 to D3). Verify the file and `heavy_run_turns_test.exs`, `heavy_hold_bound_test.exs`, `budget_test.exs` pass on the check host. {tokens: 40000}
  Fault-injection plan: packages/gatehouse/lib/gatehouse/heavy_run.ex -- `machine_cap/0` reads the inputs on every call; "a run sizes its slots once" fails with 6
  Fault-injection plan: packages/gatehouse/lib/gatehouse/heavy_run.ex -- `short/2` ignores the other slots held; "a taker under the reserve starts when no other slot is held" never starts
  Fault-injection plan: packages/gatehouse/lib/gatehouse/heavy_run.ex -- `short/2` reads free memory under a pin; "a pinned count does not wait under the reserve" never starts
  Fault-injection plan: packages/gatehouse/lib/gatehouse/heavy_run.ex -- `turn_ports/1` starts past `machine_slots/0`; "the slots are the first ports of a span the schedulers keep" fails on `slot_span/0`
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run.ex -- machine_cap/0 reads the inputs on every call
  Caught-by: packages/gatehouse/test/gatehouse/machine_slots_memory_test.exs -- "a run sizes its slots once, so its own lanes' memory does not shrink them"
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run.ex -- short/2 ignores whether another slot is held
  Caught-by: packages/gatehouse/test/gatehouse/machine_slots_memory_test.exs -- "a taker under the reserve starts when no other slot is held"
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run.ex -- short/2 reads free memory under a pin
  Caught-by: packages/gatehouse/test/gatehouse/machine_slots_memory_test.exs -- "a pinned count does not wait under the reserve"
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run.ex -- the turn ports and slot_span follow machine_slots, not the schedulers
  Caught-by: packages/gatehouse/test/gatehouse/machine_slots_memory_test.exs -- "the slots are the first ports of a span the schedulers keep"

## 2. Gates and measurement

- [ ] 2.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate size-the-machine-slots-from-free-memory --strict` and one 178 lane gate with the affected step. Verify each exits 0. {after: 1.1} {no-behavior: gate runs} {tokens: 8000} {tier: standard}
- [ ] 2.2 {needs: host 178} After a person writes the `unit:lane` row and the 178 pin is removed, record MEASURED in design.md over one day: the most test VMs at once, swap in use and memory PSI full avg60 at each whole-suite run, against 43 VMs, 6 GB and 8%. {after: 2.1} {no-behavior: a measurement} {tokens: 4000} {tier: standard}
