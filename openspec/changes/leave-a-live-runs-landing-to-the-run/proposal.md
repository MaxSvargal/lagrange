## Why

A run lands each converged task from its own slot, through an entry of the land queue that it owns. When that landing failed, the watch could settle the entry first: it took it out of the queue and removed its lane (`packages/lagrange_loop/lib/lagrange/loop/train.ex:334`), which is the slot the run's next task works in. The run then crashed with `fatal: not a git repository`. Run 6b3712bb ended so on 2026-12-29 at 21:01 MSK, one minute after its task 1.2 failed to land, with 11 hours of work open. Run cd03bedb crashed on 2026-12-28 at 19:43 with the same words, right after a failed task landing.

## What Changes

- **`coding-loop/FR-2070`**: the watch leaves an entry whose owner still lives to that owner, with its lane.

## Non-Goals

- The entry of an owner that is gone: the watch takes it out as before.
- The way a run repairs a task that failed to land.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: MODIFIED `coding-loop/FR-2070`.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/train.ex`: one condition in the pass over failed entries.
- `packages/lagrange_loop/test/lagrange/loop/land_handoff_test.exs`: the new scenario.

## Consumers

- Every loop host that lands tasks one by one.
  Cost: one read of a process's start time per failed entry and tick.
  Escape hatch: none; an entry of a run that ended is settled at the next tick.

## Metric

| Item | Baseline (MEASURED 2026-12-29) | Target |
|---|---|---|
| Runs crashed by a removed slot | 2 in two days | 0 |
