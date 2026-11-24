## Why

`admit-gate-waiters-in-arrival-order` (`testing/FR-1277`, built on
`lane/gate-fifo` at 09db07b14) orders the waiters of
`Gatehouse.HeavyRun.hold/3` (`packages/gatehouse/lib/gatehouse/heavy_run.ex`).
A gate run waits once before that. `Gatehouse.GateSlot.hold/3` in
`packages/gatehouse/priv/mix/gate_slot.exs` is loaded by each project's
`mix.exs` before its dependencies compile, and it waits for a gate slot: a
loopback port from `GATEHOUSE_HEAVY_PORT` less 100 downwards. Each waiter
retries the bind every 500 ms on its own timer, so after a release the
fastest retry wins, not the oldest waiter. That is the lottery
`testing/FR-1277` was written against. Its Why holds the cost: MEASURED
2026-11-14 on the owner's Mac, a local `mix precommit` waited about 2.5
hours while later runs passed it, at load 45 to 94 on 14 cores. On that
Mac the slot pool holds 1 slot (`size-local-gate-slots-by-measured-peak`,
design, Evidence), so every local gate run passes through this one wait.
The script cannot call `Gatehouse.HeavyRun.Arrival`, because no Gatehouse
module is compiled when it runs (design.md, Evidence).

## What Changes

- **Slot waiters take a ticket** (`testing/FR-1317`). Before its first
  bind, `Gatehouse.GateSlot.hold/3` writes a ticket named for its arrival
  time and OS pid, in a directory beside the slot records. It binds a free
  port only while no older live waiter could bind that same port. The
  kernel still decides who holds a port, so a holder's death frees its
  port at once.
- **A dead waiter is dropped by whoever meets it.** A ticket whose process
  is gone is removed by the next waiter that reads it.
- **Ordering never refuses a gate.** When the directory cannot be written,
  the waiter prints one notice and retries unordered, as today.

## Non-Goals

- `Gatehouse.HeavyRun.hold/3` waiters (`testing/FR-1277`), and the
  admissions of the queue runner (`Gatehouse.HeavyRun.admit/1`).
- The slot count (`size-local-gate-slots-by-measured-peak`) and the
  offload to the loop host (`testing/FR-1247`), apart from leaving the
  ticket when a waiter offloads.
- One queue across the slot pool and the heavy seats.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1317` (added).

## Metric

- Slot waiters passed by a later arrival. Today it is unbounded: the
  2.5-hour wait above was passed by later runs. Target: 0. Falsified by
  two `gate slot: ... waits` lines whose later waiter took the slot first
  while the earlier one was alive and could bind that port
  (`testing/FR-1317/S1`).
- ESTIMATE, not measured: no mean saving. The total wait stays the same,
  but the longest wait of a run on a 1-slot machine drops from unbounded
  to the sum of the holds ahead of it at arrival.

## Impact

- gatehouse: `packages/gatehouse/priv/mix/gate_slot.exs` only
  (`Gatehouse.GateSlot`, its `take` loop and a ticket section of the
  script), and `packages/gatehouse/test/gatehouse/gate_slot_test.exs`.
