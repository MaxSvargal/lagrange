## Why

MEASURED 2026-12-29 on the loop host: the Lagrange watch's ticks took 77 s to 197 s against a budget of 30 s, with the claims already refreshed in one push. Its samples name `Lagrange.Loop.Tasks.takeable/4` (11% to 39%) and `Lagrange.Loop.TrainReview.due/3` (5% to 39%). The first asks `Lagrange.Loop.Blocked.task_commit/4` (`packages/lagrange_loop/lib/lagrange/loop/blocked.ex:398`) for each of 48 waits at two refs, and each question walks 14230 commits: 0.76 s. The second builds every patch since the last review (`packages/lagrange_loop/lib/lagrange/loop/train_review.ex:426`) on every tick, only to learn that the last review is under a day old.

The same evening `cancel-prepush-runs-on-a-passed-base` stood as failed on merits and asked for a change request. Its loop had one run, and the runner itself had withdrawn it as "done on main". `packages/lagrange_loop/lib/lagrange/loop/failures.ex:172` counts every withdrawal but one kind as a failure.

## What Changes

- **`coding-loop/FR-12416`: a tick reads the history once** for all waits, and a review that waits reads names, not patches.
- **`coding-loop/FR-12417`: a run the runner withdrew itself is no failure on merits.**

Both parts are in the package `lagrange_loop`.

## Non-Goals

- The passes beside the tick: hand-backs, answers and warm builds have budgets of their own.
- A run a person closed, or one settled as impossible: it stays on merits.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-12416` and `coding-loop/FR-12417` (added).
