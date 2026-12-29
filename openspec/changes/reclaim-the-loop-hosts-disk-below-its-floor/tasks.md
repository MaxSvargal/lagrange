## 1. The floor reclaim (`deployment/FR-9183`)

- [ ] 1.1 Write `deployment/FR-9183/S1` and `S2` first in `packages/lagrange_host/test/loop_host_disk_keeper_test.exs` with the stub `df` (10% free), a fixture home, a live `sleep` as the holder and backdated trees. Then add `--floor`, `--home`, `--quiet-days` and `--dead-days` to `files/lagrange-disk-keeper`. Fault-injection plan: drop the gitdir test of a worktree (caught by S1, the live worktree goes); drop the held check (caught by S1, `held/_build` goes); drop the floor gate (caught by S2). {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_disk_keeper_test.exs` green.
- [ ] 1.2 Pass the floor, the ages and each loop account's home from `templates/lagrange-disk-keeper.service.j2` with `lagrange_disk_keeper_floor`, `lagrange_disk_keeper_quiet_days`, `lagrange_disk_keeper_dead_days` and `lagrange_disk_keeper_homes` in the role's defaults; extend `deployment/FR-1682/S3`'s ExecStart line. {after: 1.1} {tokens: 5000} {tier: standard}
  Verify: the same test file green with local plays.
- [x] 1.3 Write `deployment/FR-9183/S3` in `packages/lagrange_host/test/loop_host_disk_keeper_test.exs`, red on the base, which walks into checkouts and clusters. Then walk level by level in `home_walk` and look at a checkout's near caches only. {after: 1.2} {tokens: 20000} {tier: standard}
  Verify: the same test file green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-disk-keeper -- `home_walk` is one `find` of the whole home
  Caught-by: packages/lagrange_host/test/loop_host_disk_keeper_test.exs -- `deployment/FR-9183/S3` (the deep cache of a repository goes)
- [x] 1.4 Write `deployment/FR-9183/S4` first in `packages/lagrange_host/test/loop_host_disk_keeper_test.exs` (SCR-001), red while an ended lane keeps its fresh caches. Then add `--lanes` and `--lane-reports` to `files/lagrange-disk-keeper` and pass them from the owner's `lane_reports`. {after: 1.3} {tokens: 25000} {tier: standard}
  Verify: the same test file green with local plays.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-disk-keeper -- `ended_lane` ignores the report's last marker, then the running unit, then the live process, then the bundle
  Caught-by: packages/lagrange_host/test/loop_host_disk_keeper_test.exs -- "every pass removes an ended lane's build caches, however new, and nothing of another lane" (each of the four alone: the caches of `ready`, `unit`, `held`, the bundle go)

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix openspec.check` and the affected tests. Verify each exits 0. {tokens: 5000} {tier: gate}
