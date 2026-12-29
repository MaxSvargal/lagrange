## 1. Record the peak (`testing/FR-1310`)

- [x] 1.1 Write `testing/FR-1310/S1` and `S2` first in `packages/gatehouse/test/gatehouse/gate_slot_peak_test.exs`, running a fixture alias that starts two children holding known memory and one killed run, over a temporary `XDG_STATE_HOME`; red with no row. Then add the tree sampler and the `gate-peaks` row to `Gatehouse.GateSlot.hold/3` (design D1, D4). Verify S1, S2 and the existing gate slot tests. Oracle: a sampler that reads only the gate's own process records under 1,000 MB in S1. {tokens: 40000}
  Verify: `mix test test/gatehouse/gate_slot_peak_test.exs test/gatehouse/gate_slot_test.exs test/gatehouse/precommit_offload_test.exs` in `packages/gatehouse`, 24 passed; S1 and S2 were red with no row before the sampler.
  Fault-injection: packages/gatehouse/priv/mix/gate_slot.exs -- `tree_kib/2` sums only `[root]`, the gate's own process
  Caught-by: packages/gatehouse/test/gatehouse/gate_slot_peak_test.exs -- "testing/FR-1310/S1 a run records its tree, not its largest process" failed with "peak 491 MiB"
  Fault-injection: packages/gatehouse/priv/mix/gate_slot.exs -- `Peak.stop/2` appends a row whatever the exit status
  Caught-by: packages/gatehouse/test/gatehouse/gate_slot_peak_test.exs -- "testing/FR-1310/S2 a killed run leaves no row" failed with two rows, the `exit 3` run's among them
Decision: the Linux `memory.peak` reading of design D1 is not built: a gate's process gives no sign whether its control group is its own, and a shared group's peak would count other processes; `ps` sums the tree on both systems.

## 2. Size the slot (`testing/FR-1311`)

- [x] 2.1 After 1.1, write `testing/FR-1311/S1` to `S4` first in the same file, calling `count` with fixture rows, cores and free bytes; S1 red on the base, which returns 1. Then derive the reservation from the gate's rows in `count`, read `GATEHOUSE_GATE_SLOT_GIB`, and print the reservation and its source in the waiting line (design D2, D3). Verify S1 to S4. Oracle: taking the maximum of the rows instead of the median gives 1 slot for a row set with one 4 GiB cold run among 1.8 GiB warm runs. {tokens: 35000}
  Verify: `mix test test/gatehouse/gate_slot_peak_test.exs test/gatehouse/gate_slot_test.exs test/gatehouse/precommit_offload_test.exs` in `packages/gatehouse`, 28 passed; S1 was red before `reservation/3` existed. The reservation is `Gatehouse.GateSlot.reservation/3`, which `count/4` takes as its per-slot GiB.
  Fault-injection: packages/gatehouse/priv/mix/gate_slot.exs -- `measured/1` takes the maximum of the last rows instead of the median
  Caught-by: packages/gatehouse/test/gatehouse/gate_slot_peak_test.exs -- "testing/FR-1311/S1 a measured gate fits three slots" failed with `{"{6, :measured}", 1}` for the row set with one 4 GiB cold run
  Fault-injection: packages/gatehouse/priv/mix/gate_slot.exs -- `reservation/3` ignores `GATEHOUSE_GATE_SLOT_GIB`
  Caught-by: packages/gatehouse/test/gatehouse/gate_slot_peak_test.exs -- "testing/FR-1311/S4 the settings win" failed with `{"{6, :default}", 1}`

## 3. Measure

- [x] 3.1 {no-behavior: measurement} After 2.1, on the developer Mac run two `mix precommit --all` in two worktrees started 10 s apart, three times, with and without `GATEHOUSE_GATE_SLOT_GIB=6`; oracle: the second run's wait for a slot falls from about the first run's wall time to under 5 s; `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 10000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 4. Gates

- [x] 4.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate size-local-gate-slots-by-measured-peak --strict`. Verify each exits 0. {tokens: 15000}
  Verify: `mix precommit` green on base main at 76cb64beb, `mix gatehouse.openspec.ids` with 0 id collisions, `mix gatehouse.openspec.check` clean and `openspec validate size-local-gate-slots-by-measured-peak --strict` valid; each exited 0.
