## Why

The loop admits coder turns by count: `Lagrange.Loop.TurnSlots.take/2` and
`Lagrange.Loop.Accounts` give a turn a slot while fewer than `turns:` hold one.
The count says nothing about what the turns do to the machine. MEASURED
2026-11-14:

- The server ran 16 loops (limit `turns: 16`) on 16 cores at load average 123,
  with 14 GB of 31 GB available. Every added turn made the others slower.
- The workstation ran at load 45 to 94 on 14 cores for the day.
- `mix prepush` runs in `prepush.slice` (`deployment/FR-294`) but kept no CPU
  share under that load: a proof that takes minutes unloaded took hours.

Earlier changes size the memory, the disk and the heavy-run seats. None bounds
the run queue the turns create together.

## What Changes

- **A new turn waits while the load is over a bound** (`coding-loop/FR-412`).
  Before a turn takes a slot, the loop reads the machine's one-minute load
  average. Over `load_per_core` times the cores (default 2.0, set by
  `loop: [load_per_core:]`) the turn is not started; the change stays queued,
  `mix lagrange.loop status` says `waiting: load 123 over 32`, and the turn
  starts when the load falls. Running turns are never stopped. With no turn
  running one is always admitted, so a loaded machine cannot starve the loop.
- **A running proof is protected** (`coding-loop/FR-413`). While a unit of
  `prepush.slice` runs, the bound is half as large, so new turns yield to it
  before the machine saturates.

## Non-Goals

- Stopping or pausing a running turn.
- The number of slots (`turns:`), memory, disk and heavy-run seats.
- The CPU weight of `prepush.slice`; whether a larger weight would keep the
  proof's share under load is an open question for the owner (see design).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-412` and `coding-loop/FR-413`.

## Consumers

- Lagrange: `packages/lagrange_loop` (`Lagrange.Loop.Accounts`, `Lagrange.Loop.Status`, `Lagrange.Loop.Config`).
- Axonn, Reelsberry, RESHER: no edit; the default applies, and a product may set `load_per_core:`.

Cost: a change can wait minutes to start on a loaded host.
Escape hatch: `loop: [load_per_core: nil]` turns the check off.

## Impact

`packages/lagrange_loop`. The load reader is a seam, so tests inject a figure.

## Metric

Hours per week with one-minute load above 4 times the cores on the loop hosts,
from `uptime` samples in the host's events: target under 2, from most of the
day on 2026-11-14.
