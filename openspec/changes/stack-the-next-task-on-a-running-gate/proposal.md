## Why

The owner, 2026-12-06 (translated): "an endless coding conveyor with no stops?" A loop that has committed a task waits
for that commit's gate before it codes the next one. Lane lgasyncgate-1206 takes the gate off the turn, so the turn
ends while the gate runs; the slot still codes nothing of that change until the verdict. Gate time on 2026-12-05: 77%
not green, `red_agent` 13.7 hours; the gate is the longest wait a loop has after a dependency.

The figures and where they were read are in design.md, Evidence.

## What Changes

- **Stack an independent task (`coding-loop/FR-2117`).** While a task's commit waits on its gate, the loop starts the
  next ready task of the same change whose card (`spec-process/FR-003`) writes nothing the gated task writes or reads
  and reads nothing it writes, on top of the gated commit. At most two commits of a loop wait on gates at once.
- **Rebase on red (`coding-loop/FR-2118`).** A red gate sends its fix round first; the stacked commits are then
  rebased onto the fixed commit and gated again. A stacked task whose rebase conflicts goes back to open with its
  work kept on a ref for its next turn. A stacked commit lands only after every commit beneath it is green.

## Non-Goals

- Running the gate off the turn: lane lgasyncgate-1206.
- Stacking across changes: a change's branch holds only its own tasks.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2117`, `coding-loop/FR-2118` (added).

## Metric

- Slot-minutes under the idle cause `gate_wait` of `coding-loop/FR-562`. Baseline to measure in task 3.1. Target: half.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`, `schedule.ex`, `git.ex`.
