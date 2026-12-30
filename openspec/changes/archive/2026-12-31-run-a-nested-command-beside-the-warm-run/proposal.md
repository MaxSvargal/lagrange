## Why

On 2026-12-29 the finish gate of loop 974193bf ran in the warm checkout of loop host 178. Its step `deps.unlock` started `mix deps.unlock --check-unused`, a command of a second. That command asked the check host for a seat of its own and stood in the queue at place 4 for more than ten minutes, while the gate that started it held the warm checkout and the loop's slot.

`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:110` keeps such a command beside its parent only when `PGHOST` is set. Without it the command goes the whole route again. The turn in the warm checkout cannot help: its parent holds that lock until the command ends.

## What Changes

- **`deployment/FR-12263`: a mix command that a run in the warm checkout starts there runs beside it at once.** No seat, no queue and no second turn, while that run lives.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: deployment/FR-12263 (added).

## Non-Goals

- A command a fallback run starts in the caller's own tree: it may still use a seat that is free.
- The length of the seat queue.

## Metric

- Seconds a command started by a local run waits in the seat queue: over 600 seen on 2026-12-29; target 0.

## Impact

- `lagrange_host`: `priv/ansible/roles/loop_host/files/lagrange-mix`.
