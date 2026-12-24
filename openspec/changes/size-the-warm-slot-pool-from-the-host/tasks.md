## 1. Measure and size

- [ ] 1.1 Write `coding-loop/FR-582/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/slot_peak_test.exs` with the `systemctl` reader injected as `Lagrange.Loop.Limits` injects it; S3 is red on the base, where `loop_ended` holds no peak. Then read `MemoryPeak` when the watch sees a run unit end and write `peak_memory`, and add the per-slot memory of design D2 beside `Lagrange.Loop.Limits`. Oracle: a mean in place of the median gives 3.0 GiB and fails S1; the oldest five in place of the newest give 2.0 GiB; rounding to the nearest 0.5 GiB gives 3.0 GiB. {tokens: 60000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/slot_peak_test.exs test/lagrange/loop/limits_memory_test.exs` green, S3 red on the base.
- [ ] 1.2 After 1.1, write `coding-loop/FR-581/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/pool_size_test.exs` with cores, the slice, free memory and the held count injected; S1 and S3 are red on the base, where `HostProfile.pool/1` returns the profile's constant. Then derive the size in `HostProfile.pool/1` by design D1, reading free memory through `Gatehouse.Budget.available/0`. Oracle: leaving the held slots out of the free term gives 2 for S3 and fails it; a cap read as a floor gives 6 for S2 and fails it. {tokens: 60000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/pool_size_test.exs test/lagrange/loop/slot_test.exs` green with `slot_test.exs` unedited.

## 2. The watch and status

- [ ] 2.1 After 1.2, write `coding-loop/FR-583/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/watch_pool_full_test.exs` over a pool directory with `.owner` files and a stubbed unit starter; S1 is red on the base, where the watch starts a unit that then waits in `Slot.wait/3`. Then count free slots before a start in `Lagrange.Loop.Watch` and add the wait line, by design D3. Oracle: counting held slots against the profile's constant instead of the derived size starts nothing in a case of the file whose derived size is 3. {tokens: 50000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/watch_pool_full_test.exs test/lagrange/loop/watch_share_test.exs` green.
- [ ] 2.2 After 1.2, write `coding-loop/FR-584/S1` first in `packages/lagrange_loop/test/lagrange/loop/status_pool_test.exs`, then print the pool in the profile block and the `warning:` line by design D4, and accept `slots_reason` in `HostProfile`. Oracle: a warning printed when the cap equals the derived value fails a case of the file. {tokens: 35000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/status_pool_test.exs test/lagrange/loop/status_test.exs` green.

## 3. Converge

- [ ] 3.1 Write `deployment/FR-439/S1` to `S3` first in `packages/lagrange_host/test/loop_host_slots_cap_test.exs` as a `:local_play` test with the facts injected; S1 is red on the base, where the row's `slots` is written as it is. Then add the check of design D5 to the `loop_host` role's account tasks before the first task that changes the host, and `slots_reason` to `host_profile.exs.j2`. Oracle: a check placed after the profile template writes the file before it fails, and S1's assertion that no changed task ran fails. {tokens: 50000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_slots_cap_test.exs test/loop_host_turns_test.exs` green.

## 4. Figures, the host and gates

- [ ] 4.1 Before 1.2 lands, read from the Lagrange loop store on the loop host the loops that waited in `Slot.wait/3` on 2026-11-18 and 19, their wait hours, and the host's load and free memory over the same hours, and record them under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and the query are written here. {tokens: 15000} {no-behavior: a measurement} {tier: standard}
- [ ] 4.2 Person step after the platform deploy: drop `slots: 4` from the loop host's inventory row (or give `slots_reason`), converge, and paste the `status` profile block under this task. Verify: the block shows the derived size and no `warning:` line, or the reason. {tokens: 5000} {no-behavior: an operator step} {tier: standard}
- [ ] 4.3 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate size-the-warm-slot-pool-from-the-host --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
