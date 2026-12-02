## Why

When a task stops `blocked` with `waits_on_task`, the runner holds every
later task of the change ("an earlier task of CHANGE holds on a wait",
`packages/lagrange_loop/lib/lagrange/loop/runner.ex:780`).
Most later tasks do not need the waited task: in loop 809924ce on
2026-12-01, task 2.2 waited on the person task 2.1 (record Codex
fixtures) and the runner held 2.3, 3.1, 4.1, 5.1 and 5.2. The next loop
ran 3.1 and 4.1 green without 2.1. Unattended, the hold lasts until a
person answers.

## Evidence

- Loop 809924ce events 8826 to 8834 on 217: `verdict blocked_kind=waits_on_task`,
  then five `held ... reason=an earlier task ... holds on a wait`,
  `loop_ended outcome=waiting`.
- Loop 77ae48c2 events 8986 to 9064: 3.1 and 4.1 converged with 2.1 still open.

## What Changes

- **A wait holds only what needs it** (`coding-loop/FR-1984`): a task is
  held behind a waiting task only when it names that task in a
  `{depends ...}` marker or its text, or when it is the waiting task's
  own later step in the same numbered group; every other later task runs.

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1984` (added).

## Metric

- Tasks held behind a wait that later converged without it: 2 in loop
  809924ce; target 0, falsified by a `held` event for a task that names
  neither the waited task nor its group (`coding-loop/FR-1984/S1`).

## Impact

- lagrange_loop: the runner's hold after a `waits_on_task` verdict.
