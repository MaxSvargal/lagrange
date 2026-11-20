> Superseded in part 2026-11-18 by `admit-every-gate-run-through-one-seat`: slot sizing becomes part of seat admission; the last task (a measurement) still runs.

## Why

A gate slot reserves 6 GiB, a guess, so a developer Mac with 14 cores and
about 9 GiB free holds one gate slot and every second gate run waits.
Measured on that Mac, `mix precommit --all` peaks at 1.78 GiB for its whole
process tree (median of 3, design.md, Evidence), a third of the guess.

## What Changes

- **A gate run records its peak.** Each gate run that holds a slot appends
  one row with its gate, wall seconds and the peak resident memory of its
  process tree to the machine's slot state (`testing/FR-1310`).
- **The slot size follows the record.** A slot reserves the median peak of
  the gate's last 5 recorded runs on this machine times 1.5, rounded up to
  0.5 GiB; 6 GiB stays the size until 3 runs are recorded
  (`testing/FR-1311`).
- **The waiter says why.** The waiting line names the per-slot size and
  whether it is measured or the default.

## Non-Goals

- The core bound (`cores` over 4) and the light slots: unchanged.
- Offloading a waiting precommit (`testing/FR-1247`) and arrival order
  (`testing/FR-1277`).
- Lane memory inside `affected` (`testing/FR-1242`).
- `GATEHOUSE_GATE_SLOTS`, which still sets the count outright.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1310` and `testing/FR-1311` (added).

## Metric

- Gate slots on the measured Mac: 1 today; 3 with the measured size
  (1.78 GiB times 1.5 is 2.67, rounded to 3 GiB, and 9 GiB free holds 3,
  which the core bound of 3 also allows). ESTIMATE, not measured: a second
  concurrent local gate starts at once instead of waiting the first run's
  wall time, 90 s for a warm `mix precommit --all` and 547 s for a cold
  one on that Mac. Falsified by a recorded median peak under 3 GiB on a
  machine with 9 GiB free whose waiting line still reads 1 slot
  (`testing/FR-1311/S1`).

## Impact

- gatehouse: `priv/mix/gate_slot.exs` (`Gatehouse.GateSlot.count/3`,
  `hold/3`, a peak sampler and the record under the slot state
  directory).
- Products load the same file from `deps/gatehouse`, so Axonn, Reelsberry
  and RESHER get the size with no edit.
