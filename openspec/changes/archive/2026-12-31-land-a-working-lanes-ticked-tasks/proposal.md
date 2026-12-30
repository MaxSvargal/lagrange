## Why

On 2026-12-29 three lanes that still worked held 21 finished tasks for hours. The steward's hand-back pass reads only a report whose last line is `NAME-DONE SHA` (`packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex:146`), so a ticked task reaches `main` when its lane ends, not when it is finished.

## What Changes

- **`coding-loop/FR-12414`**: the hand-back pass also offers the tip of a lane that still works for landing, by its commit id. The branch, the worktree and the report of the lane stay as they are.

## Non-Goals

- A relaunch or an item for a working lane whose tip does not land: the lane merges `main` before its hand-back, and `coding-loop/FR-10012` already alerts for a report with a `READY` line.
- A lane that commits in a clone of its own: its commits are not in the repository the steward reads.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-12414`.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex`: the pass over the working lanes.
- `packages/lagrange_loop/test/lagrange/loop/steward_handback_land_test.exs`: the three scenarios.

## Consumers

- The steward of a host whose profile names `lane_reports`.
  Cost: one `git for-each-ref` per pass, and one `mix lagrange.ship` per tip that ticks a task.
  Escape hatch: without `lane_reports` in the host profile the pass does nothing.

## Metric

| Item | Baseline (MEASURED 2026-12-29) | Target |
|---|---|---|
| Finished tasks held by lanes that still work | 21 in three lanes | none older than two steward passes |
