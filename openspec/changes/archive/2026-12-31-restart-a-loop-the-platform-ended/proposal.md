## Why

On 2026-12-31 the main host's loop database held 113 open items "its loop failed (merits); recommended: an SCR or a task edit", and the watch started none of those changes. Their recorded errors are nearly all ends the platform caused: a moved base, a task done on main, a held dependency, a newer loop, a file the runner may not touch, or "no error recorded" (46).

## What Changes

- **`coding-loop/FR-12496`: a change is parked only when its own work failed.** An end the runner, a hold, a dependency, a moved base, a newer loop or the host caused starts the change again within the existing retries. The open items are judged again at the next tick.
- **A loop with no recorded cause starts once more**, then is a platform fault that names the loop and the missing record.
- **`coding-loop/FR-10236`: the daily prune keeps the cause of a failed loop** until a later loop of its change converges. The prune removed every event older than 14 days, the cause included.
- **Every path that ends a loop `failed` records why**: a duplicate recorded nothing; a reaped, a collected and a handed-back loop named no reason.

## Non-Goals

- A higher bound: `failed_retries`, the daily ceiling and the turn limit stay.
- A stall or a crash of the change's own work, "the turn moved no line" included: it still asks once.
- Causes already pruned before this change: such a loop gets its one new start.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-12496`; MODIFIED `coding-loop/FR-570`, `coding-loop/FR-10236`.

## Impact

- `lagrange_loop`: `failures.ex`, `crashes.ex`, `inbox.ex`, `retention.ex`, `watch.ex`, `stop.ex`, `gc.ex`, `hand_back.ex` in `packages/lagrange_loop/lib/lagrange/loop/`.

## Consumers

- The orchestrator: its inbox holds only failures that need an edit.
  Cost: after the update each tick fills the free turns of the limit until the cleared changes ran once.

## Metric

| Item | Baseline (loop database, 2026-12-31) | Target |
|---|---|---|
| Open `failed:<change>:merits` items | 113 | only those with a crash, a stalled or refused verdict, or a withdrawal for the change's own work |
