## Why

A turn that overflows can leave files it calls stable. The runner commits them with a subtask line in `tasks.md`, then puts the kept diff back and goes on in a fresh session. When the turn had edited `tasks.md` near that line, the diff conflicts with the commit just made, the runner (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:6224`) matched only a clean restore, and the `MatchError` ended the whole run. The split path beside it already keeps the committed side.

This place was found in the code. The `crashed` events of runs ac96b88a and 6f269f61 were not readable for the lane, so their stacks are not matched to it.

## What Changes

- **`coding-loop/FR-12471`**: a continued overflow puts its kept diff back the way a split does.

## Non-Goals

- The `ArithmeticError` of run d2b409f9: `11d7d54825` repaired it.
- `Runner.unmerge/3`, which restores a diff on the commit it was taken from.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-12471`.

## Impact

- `lagrange_loop`: `packages/lagrange_loop/lib/lagrange/loop/runner.ex`; no new function.

## Consumers

- The person who waits for a change: its run goes on after an overflow.
  Cost: the turn's own edit of a path in conflict stays only under the run's kept ref.

## Metric

| Item | Baseline (from the brief of 2026-12-30) | Target |
|---|---|---|
| Runs ended by a `MatchError` | 2 | 0 |
