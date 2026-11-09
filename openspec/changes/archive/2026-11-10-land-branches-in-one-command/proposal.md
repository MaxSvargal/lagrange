## Why

On 2026-11-09 the owner measured that every worktree made by hand (lanes,
the orchestrator's fix and land trees) starts with an empty `_build`, so
its first commit hook and first `mix precommit` compile every dependency
cold: about 50 minutes on the owner's Mac under load. `mix
gatehouse.lane.new` (`testing/FR-1109`) already makes a worktree from a
copy-on-write clone of the invoking checkout's `deps/` and `_build/`, but
the orchestrator's landing steps add their tree by hand and run each gate
by hand, and the orchestrator skill does not name the command for lanes.

Measured on this branch's host (14 cores, load average 19 to 29): a
fresh worktree's first `MIX_ENV=test mix compile` took 370 s with an
empty `_build` (151 apps compiled) and 126 s from a cloned `_build` (26
apps, the workspace's own path packages and `muontrap`). The whole `mix
gatehouse.lane.new` (clone, `deps.get`, compile, githooks) took 73 s,
and the tree's next compile 2 s.

## What Changes

- `mix lagrange.land BRANCH... [--name NAME]` (`coding-loop/FR-249`,
  `Ops.Land`): a `land/NAME` worktree from `origin/main` through
  `Gatehouse.OpenSpec.LaneNew`, the branches merged as the orchestrator,
  `mix precommit`, `mix openspec.check`, the ancestor check against a
  fresh `origin/main`, then the push command printed. It never pushes:
  pushing stays the caller's act under its standing permission.
- `Gatehouse.OpenSpec.LaneNew.create/3` takes `:branch`, and `mix
  gatehouse.lane.new` takes `--branch`, so the landing tree is `land/NAME`
  and the orchestrator's lane branches keep their names.
- `docs/agents/testing-runs.md`, `docs/agents/gates.md` and the
  orchestrator skill's `references/lanes.md` name the two commands.

## Non-Goals

- A second worktree command. `mix gatehouse.lane.new` already clones the
  build and prepares the tree; a `mix lagrange.worktree` would repeat it.
- Pushing, a landing queue, archive commits or review notes:
  `land-every-lane-through-one-queue` (`coding-loop/FR-155`) owns those.
- A new `Ops.Gates` step (gate freeze, 2026-11-09).

## Impact

- `ops/lib/land.ex`, `ops/lib/mix/tasks/lagrange.land.ex`,
  `ops/test/land_test.exs`.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex` and
  `lib/mix/tasks/gatehouse.lane.new.ex`: one option, default unchanged.
- Process only: no product user sees it.
