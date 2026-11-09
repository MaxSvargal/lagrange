## Why

On 2026-11-10 the orchestrator still chained the end of every lane by
hand: `mix lagrange.land`, a grep of its log for green, a fetch, `git
merge-base --is-ancestor`, the push with ssh keepalives, `git ls-remote`,
then a row typed into the decisions log. Lanes deleted their own
worktrees, woke the orchestrator with interim notices from background
gates, and no command showed the lanes on one screen.

## What Changes

- `mix lagrange.ship BRANCH... [--name NAME] [--log PATH]`
  (`coding-loop/FR-256`, `Ops.Ship`): `Ops.Land` with the same arguments,
  then, only on its green result, a fetch, the ancestor check, the push of
  `HEAD:main` with the keepalives, the `ls-remote` check that origin's
  `main` is the tree's head and, with `--log`, one decisions row with its
  undo command. Any failing step stops it with its fix and pushes nothing.
- `mix gatehouse.lane.done NAME [--branch BRANCH]` (`coding-loop/FR-257`,
  `Gatehouse.OpenSpec.LaneDone`): removes the lane's worktree and branch
  only when the branch is an ancestor of the local `origin/main`, and
  otherwise names the unmerged commits and removes nothing.
- `mix lagrange.lanes` (`coding-loop/FR-258`, `Ops.LaneTable`): one table
  of the lane worktrees beside the main checkout: branch, commits ahead,
  merged, age, uncommitted files and the OpenSpec changes with their
  status. It reads only.
- The `lagrange-lane-protocol` skill: no Monitor waits on a gate, one
  hand-back, and a lane never deletes its own worktree.
- `docs/agents/codemap.md`: a table of the orchestrator's commands.

## Non-Goals

- A new `Ops.Gates` step (gate freeze, 2026-11-09).
- Rebasing onto a moved `main`: `mix gatehouse.push` (`verification/FR-1166`)
  does that; ship stops and a second run merges `main` through the land.
- Fetching in `lane.done` or `lagrange.lanes`: both read the local
  `origin/main`, which a stale ref only makes stricter.

## Impact

- `ops/lib/land.ex` exposes its tree, environment, keepalive and ancestor
  check; `ops/lib/ship.ex`, `ops/lib/lane_table.ex`, two mix tasks and
  their tests in `ops/test/`.
- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.LaneDone`, `mix
  gatehouse.lane.done` and `test/lane_done_test.exs`.
- Process only: no product user sees it.
