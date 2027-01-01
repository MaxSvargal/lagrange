## Why

A run that starts again after an end can start its change over although tasks were finished. On 2027-01-01 change 307 of the product began again at task 1.1 after `task_land_failed` and an orphan, while its task commits were kept under a ref.

By the code: `mix lagrange.loop gc`, which the loop hosts run on a schedule, deletes the branches of ended loops and keeps one that holds unlanded commits under `refs/loop-attic/<branch>` (`coding-loop/FR-510`, `packages/lagrange_loop/lib/lagrange/loop/gc.ex:715`). The watch starts a change again only from `refs/heads/<branch>`, so after a gc it starts from the base. Whether this path took 307 is not confirmed from host records; the test reproduces the defect itself.

## What Changes

- **`coding-loop/FR-12501`** (added): where the watch starts a change again from a run's branch and gc has moved that branch to the attic, it starts from the attic ref.

## Non-Goals

- What gc removes and where it keeps it stay as they are.
- `mix lagrange.loop run CHANGE --from RUN` still needs the branch.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-12501`.

## Impact

- `lagrange_loop`: `packages/lagrange_loop/lib/lagrange/loop/watch.ex`.
- Hosts: a converge of the loop hosts brings the watch.

## Consumers

- Each change the watch starts again after a gc: its finished tasks stay finished.
  Cost: a branch an orchestrator wanted to discard is taken over while its attic ref exists.
  Escape hatch: delete `refs/loop-attic/<branch>`.

## Metric

| Item | Baseline (2027-01-01) | Target |
|---|---|---|
| Restarts that lose finished tasks kept in the attic | not counted | 0 |
