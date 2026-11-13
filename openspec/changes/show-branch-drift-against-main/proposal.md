## Why

`mix lagrange.lanes` (`coding-loop/FR-258`) shows the lane worktrees. A
lane branch with no worktree, local or on the remote, is invisible to it,
and so is how far any lane has drifted: its commits behind `main` and the
paths that would conflict when it lands. On 2026-11-05 the repository
held 83 local `lane/*` branches, 68 of them holding nothing `main` lacks,
and `lane/gates` was 18 commits ahead, 302 behind and conflicted in 10
paths. Nothing said so until someone tried to land it.

This draft keeps the one useful part of the retired
`see-the-unlanded-lanes`. Its id allocator duplicates `reserve-requirement-ids-for-each-lane`
(`verification/FR-1105`), and its lander duplicates `mix lagrange.land`
(`coding-loop/FR-249` and `FR-251`), so neither is repeated here.

## What Changes

- **`mix gatehouse.branches` reports drift.** One row per unlanded local
  or remote `lane/*` branch gives its age, its commits ahead of and behind
  `main`, the count of paths that conflict when merged with `main`, and
  the OpenSpec changes only that branch holds. A branch older than a day
  is flagged. Branches `main` already holds are counted, with the delete
  command printed and not run. It names `mix lagrange.lanes` for worktrees
  (`coding-loop/FR-401`).

## Non-Goals

- Allocating ids from unlanded branches (`verification/FR-1105`) and
  landing (`coding-loop/FR-249`, `FR-251`).
- Deleting or rebasing a lane. The report prints commands and runs none.
- Reading uncommitted work in worktrees, which `mix lagrange.lanes` shows.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-401`, beside `FR-258`.

## Impact

- `packages/gatehouse`: new `Gatehouse.Branches`, reading branch tips
  through `git for-each-ref`, `git rev-list` and `git merge-tree`, and
  `mix gatehouse.branches`.
- The lane branch pattern and the stale age are two settings under a
  `branches:` key of the gatehouse config.

## Assumptions

- A lane is a branch under `refs/heads/lane/` or `refs/remotes/*/lane/`,
  unlanded when its tip is not an ancestor of `main`. A squash landing
  leaves a lane that looks unlanded, and its conflict count shows it.
- `git merge-tree --write-tree` writes objects and no ref, index or
  worktree file.
- Stale means the tip commit is more than 24 hours old.

## Consumers

- The orchestrator and the person reading which lanes to land first.
  Cost: one mix task and one module. Escape hatch: the report is read-only,
  and `git for-each-ref` answers the same by hand.
