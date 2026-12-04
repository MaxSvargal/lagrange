## Why

Each lane-gate seat on the check host keeps its own `deps` and `_build`
from whatever tree it ran last
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:723`)
and starts every run with `mix deps.get` (`lagrange-lane-gate:725`). The
eight Lagrange seats take runs from lanes on different bases, and `main`
moved 135 to 396 commits a day this week. So a seat often compiles most of
the repository's apps, and now and then every hex dependency, for a run
that another seat compiled an hour before. The loop host's warm seeds
(`Lagrange.Loop.Warm`, `packages/lagrange_loop/lib/lagrange/loop/warm.ex:200-232`)
solve this for loop worktrees, but no seat reads them, and they hold
dependency builds only.

MEASURED 2026-11-23 on 178.172.172.255: a green Lagrange precommit unit
used a median of 1,473 s of CPU (n 67, 124,394 s in all since 2026-11-19).
Of 40 routed runs whose seat output reached the loop host's gate logs, 7
compiled 900 files or more and one compiled 12,926 files from nothing. The
measurements are under design.md, `## Evidence`.

## What Changes

- **`deployment/FR-1523`:** the check host keeps one warm build of the
  remote's `main` per repository (`deps` plus `_build/test`, repository
  apps included), refreshed at most every 30 minutes when `main` moved, and
  a seat whose build is older than that warm build starts the run from it.
- **`deployment/FR-1524`** (narrows the unconditional fetch of `deployment/FR-515`
  in `lagrange-clone-prepare`, approved `prepare-every-loop-host-clone-the-same-way`):
  a seat runs `mix deps.get` only when the run's
  `mix.lock` differs from the one its `deps` were fetched for.

## Non-Goals

- The loop host's own worktree seeds (`start-loop-worktrees-from-a-warm-build`,
  `size-the-warm-slot-pool-from-the-host`).
- Moving the compile of a routed gate off the loop host
  (`coding-loop/FR-764`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-1523` and `deployment/FR-1524` (added).

## Impact

`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`,
the loop host role's timer for the warm build, `Lagrange.Loop.Warm`
(reused for the copy rule). About 230 MB of disk per repository on the
check host.

## Metric

| Item | Baseline | Target |
|---|---|---|
| CPU of a green Lagrange precommit unit on 178, median | 1,473 s (MEASURED 2026-11-23) | under 900 s |
| Seat runs that compile 900 files or more | 7 of 40 (MEASURED 2026-11-23) | under 1 in 40 |
| `mix deps.get` per seat run | 1 (MEASURED 2026-11-23) | only on a moved lock |
