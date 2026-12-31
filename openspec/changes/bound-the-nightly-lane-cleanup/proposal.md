## Why

On 2026-12-30 the host's nightly `lagrange-seat-prune` was cut at its hour
with 564 lane worktrees standing (MEASURED, user journal: `lagrange` took
30 minutes, `resher` never ended; the seat's hour is bounded at
`packages/gatehouse/lib/gatehouse/seat/prune.ex:23`). Each worktree cost a full first-parent
listing of the base (0.65 s), a `git cherry` for an unlanded one (up to
10 s), a cold `git status` (up to 70 s) and a size count (up to 8.5 s), and
every line waited for the whole judgment. 44 landed lanes were refused for
files of other accounts that were in nobody's way, others stayed for
untracked `_build` alone, and five units `lagrange-redeliver-*`, started by
hand, stood failed for days with no record.

## What Changes

- The lane prune judges, acts and reports one worktree at a time, lists the
  base and the branches it holds once, and starts no worktree after its
  time budget; the next run begins where it stopped.
- The seat's daily run shares 2700 s among its repositories and prints each
  one as it runs.
- A file of another account keeps a worktree only where this account may
  not write its directory; ignored or untracked build output there is
  emptied as its owner through `lagrange-as`.
- Untracked `_build`, `deps` and `node_modules` are not work.
- A failed `lagrange-*` unit the loop does not name becomes an inbox item
  with its reason, and is reset.

## Non-Goals

- A longer unit timeout.
- A prune budget for a landing or `lane.new`.
- Starting a hand-started unit again.

## Capabilities

### Modified Capabilities

- `testing`: the bounded prune, what keeps a worktree.
- `coding-loop`: failed units the loop does not name.

## Impact

`packages/gatehouse` (prune, removal, seat run), `packages/lagrange_loop`
(unit collection).

## Consumers

The loop host's operator, the orchestrator's inbox and every developer seat
that runs the daily prune. A product gets the seat budget once its pinned
gatehouse carries it.
