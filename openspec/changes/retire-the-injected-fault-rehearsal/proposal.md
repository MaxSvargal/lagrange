## Why

The owner said on 2026-11-25 about the fault rehearsal of
`rehearse-the-loop-through-injected-faults`:
(quoted in English; the repository text is English only): "I think this should be temporary until all the problems are gone; do not forget to plan its removal."
Gloss: it should be temporary until all the problems are gone; plan its
removal. That change adds an exit criterion (`coding-loop/FR-895`): 14
consecutive days with every autonomy target of `coding-loop/FR-887` met,
the nightly rehearsal green and no hand act. When it holds, the loop opens
one item proposing the retirement. This change is the retirement, so that
the removal is planned and written before it is needed
(`packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex:39` is the code
the rehearsal extends).

## What Changes

- REMOVES `coding-loop/FR-888` (the fault rehearsal) and `coding-loop/FR-889`
  (its nightly run and item) and `coding-loop/FR-895` (the exit proposal,
  which has nothing left to propose).
- Removes the `--faults` switch, `Rehearsal.Faults`, `Rehearsal.Exit`, the
  second step of the nightly unit in `packages/lagrange_host`, the fixtures
  of the scratch host and the tests `fault_rehearsal_test.exs` and
  `fault_rehearsal_exit_test.exs`.
- The change starts only after the person accepts the retirement item of
  `coding-loop/FR-895`. It is not started by the loop on its own.

## Non-Goals

- The plain one-turn rehearsal of `Rehearsal.run/3`: it stays.
- Removing the recoveries the rehearsal proved; only the proof goes.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: REMOVED `coding-loop/FR-888`, `coding-loop/FR-889`,
  `coding-loop/FR-895`.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/rehearsal/faults.ex` and
  `packages/lagrange_loop/lib/lagrange/loop/rehearsal/exit.ex`: deleted.
- `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`: `--faults`
  removed.
- `packages/lagrange_host`: the nightly unit's fault step removed.
- Tests: the two fault rehearsal test files deleted.

The apps touched are `lagrange_loop` and `lagrange_host`; the modules are
`Faults` and `Exit`.

## Consumers

- None: the job is the only consumer of what is removed. The nightly unit
  keeps its own step.
  - Cost: none; it frees one scratch host for about 30 min a night.
  - Escape hatch: the git history of the removed files, and the
    alternative in design D2 that keeps a weekly rehearsal.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Nightly scratch-host minutes spent on the fault rehearsal | about 30 (design of the change it depends on) | 0 |
