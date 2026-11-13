## Why

MEASURED 2026-11-14: `packages/lagrange_loop/test/lagrange/loop/line_affinity_test.exs`
(the test at line 65) spawns `git` 363 times for 8 turns. It takes 27.7 s
alone and hit its 60 s timeout at load above 75 with three seeds running side by side.

- About 90 of the spawns are path lookups the runner repeats for one worktree:
  `rev-parse --git-path`, `--git-common-dir` and `--absolute-git-dir`
  (`Worktree.snapshot_tree/1` asks `--git-path index` on every call).
- 38 tree snapshots at 3 spawns each (`add -A`, `write-tree`, the index path)
  are taken for a worktree that has not moved since the last snapshot
  (`runner.ex` lines 852, 876, 1080, 1395, 1545 and `gate.ex:60`).

Each spawn costs a process start; at load 100 the cost is seconds, and a real
loop pays it in every turn.

## What Changes

- **Git directory lookups are cached per path** (`coding-loop/FR-414`) for the life of the worktree: the runner asks git for a
  worktree's git dir, common dir and index path once.
- **A snapshot is reused while the worktree has not moved** (`coding-loop/FR-415`). Two snapshots of one worktree with no write between them spawn once.

## Non-Goals

- Changing what a snapshot contains.
- Finding `git` once per PATH value and pid-suffixed scratch names: lane
  `lane/loop-hang` (`a628fec36`, not on `main` yet) adds `Gatehouse.Executable`
  and them. This change builds on that and is written so it still holds
  without it; it depends on no unlanded change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-414` (the lookup cache) and `coding-loop/FR-415` (the snapshot reuse).

## Consumers

- Lagrange: `packages/lagrange_loop/lib/lagrange/loop/worktree.ex` and `runner.ex` (git lookups, snapshots).
- Axonn, Reelsberry, RESHER: no edit.

Cost: none for a consumer.
Escape hatch: none needed; a snapshot that cannot be reused is taken in full.

## Impact

`packages/lagrange_loop`. Depends on nothing unlanded; when `lane/loop-hang`
lands, the cache goes through its `Gatehouse.Executable`.

## Metric

`git` spawns in `line_affinity_test.exs` (counting wrapper on PATH): target at
most 200, from 363 on 2026-11-14; wall time alone at most 18 s from 27.7 s.
