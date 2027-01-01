## Why

On 2027-01-01 the watch of the product loop ended finished runs while they landed, and the change was done and graded again. Run 99b58751 recorded `gate_run` at 14:47:21 and `inherited_red` at 14:47:25, then nothing, and at 15:18:43 got `unit_stopped` and `orphaned`: "no record for 1861 s, over the turn bound of 1800 s, and no agent process". Runs 86fbba05, 8ed3544d and 029cb045 ended the same way, and change 51 was graded three times.

A landing records no event through merge, sections, static checks, grade, push and the pre-push hook, each of which may wait for a seat, and neither does the wait between two tries. `coding-loop/FR-10474` excuses only a run behind another branch's live lander (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:3537`).

## What Changes

- **`coding-loop/FR-12500`** (added): a run whose branch is in the land queue under a live owner is not ended at the turn bound; the silence bound of `coding-loop/FR-1993` still ends it.

## Non-Goals

- No new event, and the silence bound, the queue and the landing steps stay as they are.
- A run that is not in the queue, or whose queue owner is gone, is judged as before.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-12500`.

## Impact

- `lagrange_loop`: `packages/lagrange_loop/lib/lagrange/loop/watch.ex`.
- Hosts: a converge of the loop hosts brings the watch.

## Consumers

- Each run that lands its own finished change: it finishes the landing instead of being graded again.
  Cost: a landing that hangs is ended after the silence bound (four times `limit_wait` unless set) instead of the turn bound.
  Escape hatch: `loop: [silent_stop_after:]`.

## Metric

| Item | Baseline (2027-01-01) | Target |
|---|---|---|
| Runs ended while their own landing was alive | 4 (99b58751, 86fbba05, 8ed3544d, 029cb045) | 0 |
