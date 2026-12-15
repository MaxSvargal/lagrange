## Why

A landing that the train returns (`land_returned`: a rebase conflict, a red handback) is repaired by its own run: the watch resumes the change and the runner turns the return into a fix or merge turn (`coding-loop/FR-641`). But the watch orders startable changes by priority, waiting count and id (`coding-loop/FR-492`, `packages/lagrange_loop/lib/lagrange/loop/watch.ex:705`) and puts the returned change among new work. On a full machine new starts take every free slot first. `retry-a-converge-on-a-transient-host-fault` was returned at rebase on 2026-12-14 14:27Z; its wait said "the machine's limit of 40 loops at once", and more than 100 new loops started after it while it was never resumed. Its finished work waited a day for a slot.

## Evidence

- 178 loop DB `lagrange_loop_gate`, 2026-12-14 14:27Z: `land_returned` for `retry-a-converge-on-a-transient-host-fault`, newest handed event; more than 100 `loops` rows started after it, none for that change, by 2026-12-15 08:40Z.

## What Changes

- **Returned first (`coding-loop/FR-10157`).** `Lagrange.Loop.Train.returned/1` gives the changes whose newest handed event is `land_returned`. The watch sorts those before every other startable change, then by the `coding-loop/FR-492` order. Finished work lands before new work starts. `base_moved: :merge` and the conflict repair itself are unchanged; they already exist.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-10157` (added). It puts returned changes ahead of the start order of `coding-loop/FR-016` and `coding-loop/FR-492` (SCR-002 of `start-a-loop-when-a-change-is-approved`).

## Non-Goals

- A new hand-back mechanism: the runner's `land_returned` to `fix` turn (`coding-loop/FR-641`) already makes the merge task.
- Locks: a returned change still waits on a conflicting lock.

## Metric

- Hours from `land_returned` to the change's next loop start: about 18 for `retry-a-converge-on-a-transient-host-fault`. Target under one watch tick when a slot frees.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/train.ex`: `returned/1`; `waiting/1` reads the same newest events.
- `packages/lagrange_loop/lib/lagrange/loop/watch.ex`: the context holds `returned`, `decide/2` sorts it first.
- `packages/lagrange_loop/test/lagrange/loop/watch_returned_first_test.exs`.
