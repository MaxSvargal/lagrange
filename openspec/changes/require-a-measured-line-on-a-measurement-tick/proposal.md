## Why

Finding F3 of `~/lanes/gatecost-1126.md` (lane gatecost-1126, 2026-11-26): loop 2f2a041c ticked tasks 2.4, 4.2, 5.2, 6.1, 6.3 and 7.1 with no record. Those tasks were measurements, marked `{no-behavior: measurement}`, and the tick left no `MEASURED` line, so a reader cannot tell a measured tick from a tick of an unrun task (platform ask A6 of lane asks-1127). The report recommends a task_ledger rule.

`packages/gatehouse_openspec/lib/gatehouse/open_spec/task_ledger.ex:25` matches the `{no-behavior: reason}` marker and `:123` documents it as needing no test note; nothing asks the marker's reason to be backed by a record. The existing `MEASURED` rules are about budgets and ceilings (`openspec/changes/give-every-repository-one-gate-ladder-and-lane-worker/specs/gates/spec.md:63`), not about ticks.

## What Changes

- **A measurement tick needs a `MEASURED` line (`verification/FR-1578`).** A commit that ticks a task whose line holds `{no-behavior: measurement}` SHALL add, in the same commit, a line `MEASURED <date>` with a figure in `docs/agents/measurements.md` or the change's design Evidence; the `task_ledger` step names a tick without one.
- **A reading tick needs its design edit.** A task whose line says it records a figure into the design needs that file in the same commit.

## Non-Goals

- What a measurement measures: the task.
- Old ticks: the step judges new ticks only.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-1578` (added); it extends the task ledger's rules.

## Metric

- Measurement ticks with no record: 6 in loop 2f2a041c (gatecost-1126 F3). Target 0.

## Impact

- `gatehouse_openspec`: `Gatehouse.OpenSpec.TaskLedger` and its test.
