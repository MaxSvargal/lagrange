## Why

A detached run started by `mix gatehouse.remote GATE --detach`
(`packages/gatehouse/lib/mix/tasks/gatehouse.remote.ex:70`) keeps its seat
and its heavy tickets until it ends, even once a newer tree of the same branch
was sent for the same gate. On 2026-11-24 an Axonn hotfix prepush waited
queued behind the earlier run of its own branch, whose heavy guard outlived
the stopped lane-gate unit, until both were stopped by hand.
The operator, 2026-11-24, choosing all three automation proposals: "All three. Take Linux into account too."

## Evidence

- 2026-11-24, Axonn hotfix 1124g: queued on 217 behind run 1124f of the same
  branch and gate until 1124f's unit and its orphaned heavy guard were stopped.

## What Changes

- `mix gatehouse.remote GATE --detach` records each detached run's seat, gate,
  branch and id under `<git-common-dir>/gatehouse/` and, once the seat has
  started the new run, cancels the earlier detached run of the same seat, gate
  and branch through the existing `cancel` (`testing/FR-1502`), naming it.
- `testing/FR-1506` says so.

## Non-Goals

- Superseding attached runs, runs of another branch or gate, or runs another
  checkout of the repository did not start.

## Decisions

- 2026-11-24, operator: approved with the two other automation changes of the
  day (`seed-a-new-worktree-from-the-main-checkout`,
  `refresh-dependencies-weekly-on-the-loop-host`). Recorded here as given.
- The branch is the REF when one is given, else the checkout's branch; a
  detached HEAD with no REF records nothing and supersedes nothing.
