## Why

A person who presses Stop while a finished step's after-checks run (a
sandbox codegen, a compile) is told no step is running, and the build hands
off to the next step as if nothing was pressed. The checks are part of the
step the person sees working; the stop must hold there. The after-checks run
inside the finished stage's settlement
(`packages/lagrange_engine/lib/lagrange/engine/stage_settlement.ex:271`), where
the pause looked only for an open stage
(`packages/lagrange_engine/lib/lagrange/engine/pause.ex:497`).

## Evidence

- 2026-11-27, operator, Axonn production: Stop answered "no step is running"
  twice while the coder's checks ran; the third press, after the hand-off,
  stopped the next step.

## What Changes

- **A run whose step is being checked can be paused (`engine/FR-623`).**
  `Lagrange.Engine.Pause.request/2` on a running run with no open stage parks
  it on its newest stage when that stage finished `:ok` and has not handed
  off.
- The stop ends the after-checks in flight; the settlement hands off nothing
  while the run is paused.
- Resuming settles that stage again: its after-checks run anew, then the run
  goes where they route it.

## Non-Goals

- No interruption of a command the checks started on a sandbox host beyond
  ending the process that waits on it.
- No change to stopping before the first stage or after a hand-off.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `engine`: `engine/FR-623` (added).

## Impact

`Lagrange.Engine.Pause` and `Lagrange.Engine.StageSettlement`.

## Metric

Stops answered "no step is running" while a step's checks run: target 0.
