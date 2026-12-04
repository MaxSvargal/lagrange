## 1. Ordered slot waiters (`testing/FR-1317`)

- [x] 1.1 Write `testing/FR-1317/S1` to `S5` first in `packages/gatehouse/test/gatehouse/gate_slot_test.exs`, starting OS processes that load `priv/mix/gate_slot.exs` with a temporary `XDG_STATE_HOME`, a free `GATEHOUSE_HEAVY_PORT` range and per-process retry intervals. S1 and S3 are red on the base, where C wins in S1. Then add the ticket section to the script, in the shape of `Gatehouse.HeavyRun.Arrival` on `lane/gate-fifo`. Take a ticket after the first failed walk, or before it when older live tickets exist. Bind port P only while no older live ticket's kind includes P. Leave the ticket on each exit path, and fall back unordered with one notice (design D1 to D4). Verify S1 to S5 and the file's existing pool and offload tests. Oracle: ordering across kinds without D2's port rule fails S3, where G waits behind H. {tokens: 55000}
Verify: `mix test test/gatehouse/gate_slot_test.exs test/gatehouse/gate_slot_peak_test.exs test/gatehouse/precommit_offload_test.exs` in `packages/gatehouse`, 33 passed; S1 was red with ordering removed, where C came in first.
Fault-injection: packages/gatehouse/priv/mix/gate_slot.exs -- `take/5` binds no port while any older live ticket exists, ordering across kinds without D2's port rule
Caught-by: packages/gatehouse/test/gatehouse/gate_slot_test.exs -- "testing/FR-1317/S3 a heavy waiter does not block a port it cannot use" failed with "none of 2 waiters came in"
Fault-injection: packages/gatehouse/priv/mix/gate_slot.exs -- `offered/3` keeps the ticket while the run is on the loop host
Caught-by: packages/gatehouse/test/gatehouse/gate_slot_test.exs -- "testing/FR-1317/S5 a waiter that moves to the loop host leaves the line" failed on `refute ticket?(context.dir, a)` while A ran on the loop host
Decision: a ticket holds the ports its waiter may take, rewritten when the pool size changes, so the port rule of D2 reads only the ticket files.
Decision: a waiter leaves its ticket before a loop host attempt and takes the same place back when the attempt falls back to a local run.
Decision: `GATEHOUSE_GATE_SLOT_RETRY_MS` sets the retry interval (500 ms), which S1 and S5 need to make a later waiter retry sooner.
Decision: a slot record that cannot be written no longer stops the run; the holder keeps a token its descendants check by its pid, which S4's read-only state directory needs.

## 2. Measure

- [x] 2.1 {no-behavior: superseded} After 1.1 reaches the Mac seat, for one week, compare the `gate slot: ... waits` lines with the slot records. Oracle: no waiter took a slot while an older live waiter of a kind that could use it was waiting. Write the count with `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 8000}
Decision: superseded by admit-every-gate-run-through-one-seat, which replaces the gate slot with the seat and measures admission in its own task 3.2; the operator closed this change in chat on 2026-11-24.

## 3. Gates

- [x] 3.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate admit-pre-compile-gate-waiters-in-arrival-order --strict`. Verify that each exits 0. {tokens: 15000}
Verify: `mix precommit` green on base main at 76cb64beb, `mix gatehouse.openspec.ids` with 0 id collisions, `mix gatehouse.openspec.check` clean and `openspec validate admit-pre-compile-gate-waiters-in-arrival-order --strict` valid; each exited 0.
