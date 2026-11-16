## 1. Record the peak (`testing/FR-1310`)

- [ ] 1.1 Write `testing/FR-1310/S1` and `S2` first in `packages/gatehouse/test/gatehouse/gate_slot_peak_test.exs`, running a fixture alias that starts two children holding known memory and one killed run, over a temporary `XDG_STATE_HOME`; red with no row. Then add the tree sampler and the `gate-peaks` row to `Gatehouse.GateSlot.hold/3` (design D1, D4). Verify S1, S2 and the existing gate slot tests. Oracle: a sampler that reads only the gate's own process records under 1,000 MB in S1. {tokens: 40000}

## 2. Size the slot (`testing/FR-1311`)

- [ ] 2.1 After 1.1, write `testing/FR-1311/S1` to `S4` first in the same file, calling `count` with fixture rows, cores and free bytes; S1 red on the base, which returns 1. Then derive the reservation from the gate's rows in `count`, read `GATEHOUSE_GATE_SLOT_GIB`, and print the reservation and its source in the waiting line (design D2, D3). Verify S1 to S4. Oracle: taking the maximum of the rows instead of the median gives 1 slot for a row set with one 4 GiB cold run among 1.8 GiB warm runs. {tokens: 35000}

## 3. Measure

- [ ] 3.1 {no-behavior: measurement} After 2.1, on the developer Mac run two `mix precommit --all` in two worktrees started 10 s apart, three times, with and without `GATEHOUSE_GATE_SLOT_GIB=6`; oracle: the second run's wait for a slot falls from about the first run's wall time to under 5 s; `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 10000}

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate size-local-gate-slots-by-measured-peak --strict`. Verify each exits 0. {tokens: 15000}
