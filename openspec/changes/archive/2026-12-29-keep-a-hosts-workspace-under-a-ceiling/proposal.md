## Why

What the loop and the gates leave on disk is removed only in one case,
so a loop host fills in hours. MEASURED 2026-11-13 (orchestrator, server
inventory of the loop host):

- `mix lagrange.loop gc` removes only worktrees recorded on ended loops
  in the loop store (`coding-loop/FR-026`). 85 `plan/*` and `loop/*`
  worktrees whose branches the base already holds have no gc action and
  hold 31.5 GB, 37% of the worktree space.
- 27 unmerged worktrees of no live run (29.6 GB) have no age rule.
- gc reports loop `4c7f853d` "runner gone" while its systemd unit is
  active: liveness is `kill -0` on the recorded owner pid.
- Nothing removes `/tmp/gl-*` (1697 directories over 8 days),
  `/tmp/loop-base-*` (7.8 GB) or `~/loops/_wt/*`, nothing prunes Docker
  images and build cache (16.7 GB reclaimable over two accounts), and
  nothing caps the journal (1 GB).
- Free disk on the host fell from 113 GB to 79 GB within a few hours.

On the Mac the gates leak the same way. MEASURED 2026-11-13 under
`$TMPDIR`: 31 `gatehouse-shadow-*` and 14 `gatehouse-handback-*`
directories (`du` 17 GB in one pass; 24 GB by the orchestrator's count),
14 of the 45 not registered in the Lagrange checkout's `git worktree
list`, and 5 registered ones `prunable`. A hand-back removes its trial
worktree in an `after` block, which a killed VM never runs; a shadow
worktree is keyed by its checkout and outlives it.

`keep-lanes-from-filling-the-disk` adds a free-space floor and
`mix gatehouse.lanes.prune` for lane worktrees; it covers none of the
above.

## What Changes

- **gc follows the base, not only the store** (`coding-loop/FR-352`).
  gc removes a clean `plan/*` or `loop/*` worktree whose branch the base
  holds and that no live run uses, whether or not the store records it,
  and deletes the branch.
- **Unmerged work ages out without being lost** (`coding-loop/FR-353`).
  A worktree of no live run, older than `loop: [worktree_ttl_days:]`
  (default 3), has its uncommitted changes committed to
  `refs/loop-attic/<branch>` and is removed; its branch stays. A run is
  live when its systemd unit is active, or, with no unit, when its
  owner pid answers.
- **The gates reap their own temporary worktrees** (`testing/FR-1232`).
  Every gate entry point first removes `gatehouse-handback-*` trial
  worktrees whose owner process is gone and `gatehouse-shadow-*`
  worktrees unused for 2 days or whose checkout is gone, then runs
  `git worktree prune`.
- **The loop host keeps its scratch under a ceiling** (`deployment/FR-357`).
  The `loop_host` role installs `systemd-tmpfiles` rules for `/tmp/gl-*`,
  `/tmp/loop-base-*` and `~/loops/_wt/*` (age 1 day), a daily timer that
  runs `gc`, the TTL rule and `docker builder prune` and `docker image
  prune` for each loop account (keeping 2 days), and a journald
  `SystemMaxUse` (default 500M).

## Non-Goals

- Removing a branch with work the base does not hold.
- Per-tenant disk quotas: `budget-each-loops-machine-share` owns them.
- Making a worktree's `_build` smaller.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-352` and `coding-loop/FR-353`.
- `testing`: ADDED `testing/FR-1232`.
- `deployment`: ADDED `deployment/FR-357`.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/gc.ex`: base-held worktrees,
  the TTL with the attic ref, unit-based liveness.
- `packages/lagrange_loop/lib/lagrange/loop/config.ex`:
  `worktree_ttl_days`.
- `packages/gatehouse/lib/gatehouse/handback.ex` and the plugin's
  `gate-worker.sh`: a reaper called at entry.
- `packages/lagrange_host/priv/ansible/roles/`: the `loop_host` role's
  tmpfiles, timer and journald drop-in, with Molecule assertions.

## Target

On the loop host, worktree plus temporary space under 20 GB after a day
of runs, held for 7 days, and free disk never more than 10 GB below its
value after the last converge. On a developer Mac, gatehouse temporary
directories under 5 GB and no `prunable` entry in `git worktree list`
after a week.
