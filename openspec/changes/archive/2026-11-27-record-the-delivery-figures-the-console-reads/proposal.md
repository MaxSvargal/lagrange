## Why

The owner asked on 2026-11-19 for the console to show, beside idle
time: lead time and tasks landed per day, queue and run time and cache
share per gate step, reds by cause with false reds apart, returns from
the train per change, tokens per landed task by model, questions per
change and their answer time, SCRs and rewritten tasks per change, and
the time to set up a lane and compile in it. Most of these are recorded
already (`verification/FR-1130` to `FR-1133`, `coding-loop/FR-168` to
`FR-170`, `testing/FR-1083`). Five are not:

- A step taken from the cache writes no `gate_step` event; only the
  run's step count holds it (`packages/gatehouse/lib/gatehouse/catches.ex:62`),
  so the cache share of one step cannot be read.
- No event says how long a step waited for a slot before it ran.
- No run records the toolchain it ran on, so a red caused by a changed
  toolchain, image or registry reads as a code defect.
- `mix gatehouse.lane.new` records nothing about its own duration.
- Nothing counts task lines rewritten after a change started, and the
  cost report splits tokens by kind, not by model.

## What Changes

- **Every step of a gate run is one event, with its queue time**
  (`testing/FR-1386`). A step that did not run writes a `gate_step`
  with its status and 0 seconds; a step that ran adds `queued_ms`.
- **A gate run records its environment** (`testing/FR-1387`): a
  fingerprint of the toolchain versions, the dependency lock and the
  image digest.
- **Reds are reported by cause** (`verification/FR-1351`): real
  defect, flaky, overload, environment, external drift, lost; flaky and
  overload together are the false reds.
- **A lane's setup is timed** (`verification/FR-1352`): `lane.new`
  appends `lane_setup` with the seconds of each stage.
- **Rewritten tasks and tokens by model are reported**
  (`verification/FR-1353`, `FR-1354`).
- **The console gets a Delivery page** (`monitoring-console/FR-011`)
  that reads these with the figures recorded today.

## Non-Goals

- Returns from the train and landing waits: `record-agent-work-in-one-event-shape`
  task 5.4 makes the queue write them, and `verification/FR-1130`
  counts them.
- Classifying a verdict row on the host: `coding-loop/FR-354`
  (`act-on-every-red-verdict-at-once`); this change reads its classes.
- Any change to how a step is admitted, cached or retried.

## Metric

- Steps of a precommit with a `gate_step` event: from the ones that ran
  to all of them.
- Reds of a week with a cause other than `unknown`: from none to every
  red with a readable run.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1386` and `FR-1387`.
- `verification`: adds `verification/FR-1351` to `FR-1354`.
- `monitoring-console`: adds `monitoring-console/FR-011` (the
  capability is added by `watch-the-platform-from-a-console-app`).

## Impact

- `packages/gatehouse`: `Gatehouse.Catches` writes a row per step and
  the run's `env`; the gate runner stamps when a step became ready.
- `packages/gatehouse_openspec`: `mix gatehouse.lane.new` appends
  `lane_setup`; `Gatehouse.OpenSpec.Metrics` gains the reds, rewrites
  and per-model tables.
- `apps/lagrange_console`: the Delivery page.

## Consumers

- Lagrange's own loop and orchestrator: `mix gatehouse.metrics` prints the new tables in its weekly report, and the heavy-run seat (`packages/gatehouse/lib/gatehouse/heavy_run/seat.ex`) can read queue time per step.
- RESHER: the same events in its checkout, read by the same console.

Cost: event fields in two packages, three metric tables, one console page.
Escape hatch: a reader ignores the new fields; an event without them reads `not collected`.
