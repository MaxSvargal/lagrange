## 1. Prune unused tagged images (target: 0 unused name-tagged images older than 24 h on a seat)

- [ ] 1.1 Write `testing/FR-1552/S1` and `S2` first in `packages/gatehouse/test/gatehouse/docker_image_prune_test.exs` with a fake docker command table; both are red on the base. Then build `Gatehouse.Docker.Prune` and call it from the reclaim. Verify the two scenarios and `packages/gatehouse/test/gatehouse/heavy_run_disk_test.exs`. Fault-injection plan: drop the container-use check; S1 removes `b:latest` and fails. Second: drop the keep list; S2 removes `postgres:17`. Oracle: an `-a` prune without the age filter fails S1. {tokens: 30000}

## 2. See an ended lane's worktree as finished (target: 0 clean pushed worktrees with no live lane kept)

- [ ] 2.1 Write `testing/FR-1553/S1` and `S2` first in `packages/gatehouse/test/gatehouse/worktrees_ended_lane_test.exs`; red on the base. Then extend `Gatehouse.Worktrees.plan/1`. Verify both and `packages/gatehouse/test/gatehouse/worktrees_prune_test.exs`. Fault-injection plan: ignore the live-lane check; S2 removes the live lane. Second: ignore dirty state; S2 removes the dirty one. Oracle: a head not on any remote branch is kept with `unpushed`. {tokens: 30000}
