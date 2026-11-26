## Why

The owner asked on 2026-11-18 for the console's Gates page to show each
step's economics, CPU share included. A `gate_step` event holds the
step's wall seconds and the seat's load maximum
(`packages/gatehouse/lib/gatehouse/catches.ex:177`), not the CPU it
used, so a step that waits on a lock and a step that keeps eight cores
busy for the same minute look alike. Test lanes already sum their
process tree's CPU milliseconds (`Gatehouse.Tests.Watch`,
`testing/FR-1242`), but the sum feeds the slot pool and is dropped.

## What Changes

- **A gate step records its CPU seconds** (`testing/FR-1388`). Each
  `gate_step` event gains `cpu_s`: the CPU time of the OS processes the
  step started plus the BEAM's CPU while the step ran, shared among the
  steps running at once by their reductions. A step that cannot be
  measured writes no `cpu_s`, never 0.

## Non-Goals

- Peak memory per run: `testing/FR-1310`
  (`size-local-gate-slots-by-measured-peak`).
- Any change to slot admission or to the step's wall seconds.
- The console's page: `watch-the-platform-from-a-console-app`.

## Metric

- Gate steps with `cpu_s` in a day of events: from 0 % to every step
  that ran.
- Overhead of the measure: under 1 % of a precommit's wall time.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1388`.

## Impact

- `packages/gatehouse`: `Gatehouse.Gates.counted/3` reads the CPU
  before and after a step; `Gatehouse.Tests.Watch` hands its tree sum
  back; `Gatehouse.Catches.step_data/3` writes `cpu_s`.

## Consumers

- Lagrange's own heavy-run seat: `packages/gatehouse/lib/gatehouse/heavy_run/seat.ex` reads `gate_step` events and can weigh a step by its CPU, not its wall time; the console's Gates page (`monitoring-console/FR-004`) shows it.
- RESHER: the same field in its own events, read by the same console.

Cost: one field and two readers in one package.
Escape hatch: a reader ignores `cpu_s`; an event without it reads `not collected`.
