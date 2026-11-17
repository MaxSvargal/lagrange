## 1. One prune function

- [ ] 1.1 Write `Gatehouse.Worktrees.Prune` in `packages/gatehouse/lib/gatehouse/worktrees/prune.ex` with `run/2` (design D1), move the report loop of `mix gatehouse.lanes.prune` into it and make the task call it. First add a test in `packages/gatehouse/test/gatehouse/worktrees_prune_test.exs` for `:only`, `:dry_run` and the returned map, and a guard that `Prune` is the only caller of `Worktrees.remove/2`. Verify the existing `testing/FR-1060/S1` to `S5` tests unchanged. Oracle: an `:only` that removes an unclean worktree fails the test.

## 2. Landing prunes

- [ ] 2.1 Write `testing/FR-1340/S1` to `S3` in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_prune_test.exs`, then call `Prune.run(root, only: [branch])` from `Gatehouse.OpenSpec.Land` after a merge, catching and printing a failure (design D2). Verify S1 to S3 and the existing land tests. Oracle: pruning every worktree fails S3; letting a prune error fail the landing fails the S2 variant with a failing prune.

## 3. `lane.new` makes room

- [ ] 3.1 Write `testing/FR-1341/S1` to `S3` in `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_prune_test.exs` with the `:disk_free_bytes` override, then call `Gatehouse.Disk.status(:prepush, root: root)` and `Prune.run/2` at the head of `LaneNew.create/3` (design D3). Verify S1 to S3 and `lane_new_test.exs`. Oracle: pruning above the floor fails S2; creating the worktree before the prune fails S1.

## 4. Seat agent

- [ ] 4.1 Write `testing/FR-1342/S1`, `S2` and `S4` in `packages/gatehouse/test/mix/tasks/gatehouse_seat_install_test.exs` with an injected home directory, OS and `launchctl` runner, then write `Gatehouse.Seat` and `mix gatehouse.seat.install` (design D4). Verify S1, S2 and S4. Oracle: a rewrite of an unchanged plist fails S2; a plist written on a non-macOS seat fails S4.
- [ ] 4.2 Write `testing/FR-1342/S3` in the same test file, then write `mix gatehouse.seat.prune`. Verify S3. Oracle: an unclean or unmerged worktree removed fails S3; stopping at the missing path fails S3.
- [ ] 4.3 Add one line to the seat setup note in `docs/agents/` naming `mix gatehouse.seat.install`, and list the two tasks in `docs/agents/codemap.md`. {no-behavior: docs}

## 5. Gates

- [ ] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate prune-merged-worktrees-without-being-asked --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic}
