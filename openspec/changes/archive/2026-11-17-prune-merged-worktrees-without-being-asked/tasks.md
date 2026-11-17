## 1. One prune function

- [x] 1.1 Write `Gatehouse.Worktrees.Prune` in `packages/gatehouse/lib/gatehouse/worktrees/prune.ex` with `run/2` (design D1), move the report loop of `mix gatehouse.lanes.prune` into it and make the task call it. First add a test in `packages/gatehouse/test/gatehouse/worktrees_prune_test.exs` for `:only`, `:dry_run` and the returned map, and a guard that `Prune` is the only caller of `Worktrees.remove/2`. Verify the existing `testing/FR-1060/S1` to `S5` tests unchanged: 13 of 13 pass. Oracle: an `:only` that removes an unclean worktree fails the test.
  - Fault-injection: replaced the `:only` filter in `Prune.run/2` with one that keeps every entry
  - Caught-by: `packages/gatehouse/test/gatehouse/worktrees_prune_test.exs` (3 of 4 pass, the `:only` test fails)

## 2. Landing prunes

- [x] 2.1 Write `testing/FR-1340/S1` to `S3` in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_prune_test.exs`, then call `Prune.run(root, only: [branch])` from `Gatehouse.OpenSpec.Land` after a merge, catching and printing a failure (design D2). Verify S1 to S3 and the existing land tests: 7 of 7 pass. Oracle: pruning every worktree fails S3.
  - Fault-injection: changed `only: [branch]` to `only: nil` in `Land.prune_landed/2`
  - Caught-by: `land_prune_test.exs` `testing/FR-1340/S3` (2 of 3 pass)
  - Added later: a `:prune` option on `Land.run/2` and a test that a raising prune still reports `landed`. Fault-injection: narrowed the `rescue` in `Land.prune_landed/2` to `ArgumentError`. Caught-by: `land_prune_test.exs` "a prune that raises does not fail the landing" (3 of 4 pass)
- [x] 2.2 Every other landing path prunes too (design D6): add `Ops.Land.prune/2` in `ops/lib/land.ex`, call it from `Ops.Land.Batch.run/3` after a pushed batch and from `Ops.Ship.run/3` after the confirmed push. Verify `ops/test/land_prune_test.exs`, `land_batch_test.exs` and `land_test.exs`: 29 of 29 pass. Oracle: a prune that removes the worktree of a branch the push did not land fails `ops/test/land_prune_test.exs`.
  - Fault-injection: none run beyond 2.1; `Ops.Land.prune/2` is a thin wrapper over the `Prune.run/2` that 1.1 and 2.1 inject against
  - Caught-by: `ops/test/land_prune_test.exs` for the `only` scope

## 3. `lane.new` makes room

- [x] 3.1 Write `testing/FR-1341/S1` to `S3` in `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_new_prune_test.exs` with the `:disk_free_bytes` override, then call `Gatehouse.Disk.status(:prepush, root: root)` and `Prune.run/2` at the head of `LaneNew.create/3` (design D3). Verify S1 to S3 and `lane_new_test.exs`: 19 of 19 pass. Oracle: pruning above the floor fails S2.
  - Fault-injection: made the `make_room/1` condition always true
  - Caught-by: `lane_new_prune_test.exs` `testing/FR-1341/S2` (2 of 3 pass)

## 4. Seat agent

- [x] 4.1 Write `testing/FR-1342/S1`, `S2` and `S4` in `packages/gatehouse/test/mix/tasks/gatehouse_seat_install_test.exs` with an injected home directory, OS and `launchctl` runner, then write `Gatehouse.Seat` and `mix gatehouse.seat.install` with `--no-load` (design D4). Verify S1, S2 and S4: 5 of 5 pass. Oracle: a rewrite of an unchanged plist fails S2; a plist written on a non-macOS seat fails S4.
  - Fault-injection: (a) `changed? = true` always; (b) the OS check always macOS
  - Caught-by: (a) `testing/FR-1342/S2`; (b) `testing/FR-1342/S4`
- [x] 4.2 Write `testing/FR-1342/S3` in the same test file, then write `mix gatehouse.seat.prune`. Verify S3. Oracle: an unclean or unmerged worktree removed fails S3; stopping at the missing path fails S3.
  - Fault-injection: widened the `:only` filter of `Prune.run/2` (the one verdict the run reaches); the loop's skip of a missing path is covered by the S3 assertion on its log line
  - Caught-by: `worktrees_prune_test.exs` and S3 in `gatehouse_seat_install_test.exs`
- [x] 4.3 Add one note to `docs/agents/testing-runs.md` naming `mix gatehouse.seat.install`, and list the two tasks in `docs/agents/codemap.md`. {no-behavior: docs}
- [x] 4.4 The dev1 timer through the `loop_host` role (design D7): `tasks/seat_prune.yml`, two templates and two defaults in `packages/lagrange_host/priv/ansible/roles/loop_host`, included from `account.yml`. Write `packages/lagrange_host/test/loop_host_seat_prune_test.exs` first (registry, units, enabling, second converge `changed=0`, no timer without a checkout). Verify the three tests: 3 of 3 pass. Oracle: a unit written without the schedule, or a second converge that reports a change, fails the test.
  - Fault-injection: none run; the test asserts the registry bytes, the unit text, the wants link, the `systemctl` call and `changed=0`
  - Caught-by: `packages/lagrange_host/test/loop_host_seat_prune_test.exs`

## 5. Gates

- [x] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate prune-merged-worktrees-without-being-asked --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic}
