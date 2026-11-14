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

The same gate step, on the same kind of tree, varies 7 to 10 times with the
load it runs under. MEASURED 2026-11-14 on the loop host, from the per-step
tables of the 12 most recent Lagrange `mix prepush` runs that wrote one:

| Step | Shortest | Longest | Spread |
| --- | --- | --- | --- |
| `sobelow` | 153 s | 1563 s | 10.2x |
| `boundary.packages` | 253 s | 1853 s | 7.3x |
| `affected` | 65 s | 2552 s | 39x (its test set also varies) |
| `gettext` | 62 s | 254 s | 4.1x |

At the time of the snapshot the host had 16 cores, load average 116, 127 and
132 (1, 5 and 15 minutes), a run queue of 94 to 136 in `vmstat`, 11 to 15%
system time, 290 to 400 thousand context switches a second and CPU pressure
(`cpu some`) at 70% over 300 s, with no IO bound (`io some` 2%). 53 BEAM VMs
were up with 16 schedulers each: 848 scheduler threads on 16 cores. Most of
a long step's wall time is therefore waiting for a core, not work.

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

A second figure follows from the first: the spread of one step's wall time
across a week of `mix prepush` runs (longest over shortest, `sobelow` and
`boundary.packages`): target under 3x, from 10.2x and 7.3x on 2026-11-14.
