## 1. Ordered slot waiters (`testing/FR-1317`)

- [ ] 1.1 Write `testing/FR-1317/S1` to `S5` first in `packages/gatehouse/test/gatehouse/gate_slot_test.exs`, starting OS processes that load `priv/mix/gate_slot.exs` with a temporary `XDG_STATE_HOME`, a free `GATEHOUSE_HEAVY_PORT` range and per-process retry intervals. S1 and S3 are red on the base, where C wins in S1. Then add the ticket section to the script, in the shape of `Gatehouse.HeavyRun.Arrival` on `lane/gate-fifo`. Take a ticket after the first failed walk, or before it when older live tickets exist. Bind port P only while no older live ticket's kind includes P. Leave the ticket on each exit path, and fall back unordered with one notice (design D1 to D4). Verify S1 to S5 and the file's existing pool and offload tests. Oracle: ordering across kinds without D2's port rule fails S3, where G waits behind H. {tokens: 55000}

## 2. Measure

- [ ] 2.1 {no-behavior: measurement} After 1.1 reaches the Mac seat, for one week, compare the `gate slot: ... waits` lines with the slot records. Oracle: no waiter took a slot while an older live waiter of a kind that could use it was waiting. Write the count with `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 8000}

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate admit-pre-compile-gate-waiters-in-arrival-order --strict`. Verify that each exits 0. {tokens: 15000}
