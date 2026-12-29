## 1. Upgrade pushed-ref check

- [x] 1.1 Add `platform/FR-278/S1` to `packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_pushed_ref_test.exs`, running the task in a child `mix` process with the redirect in `env:`; oracle: the test fails with `d21aba33d` reverted
  Fault-injection: packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex -- `ls-remote` keeps the inherited `GIT_CONFIG_COUNT` redirect (`d21aba33d` reverted)
  Caught-by: packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_pushed_ref_test.exs -- "platform/FR-278/S1 a handed-off run accepts the remote's main"

## 2. Docker reclaim

- [x] 2.1 In `Gatehouse.HeavyRun.DockerDisk.check!/1`, below the floor and unless `docker_reclaim: false`, run the three prune commands, print the freed space, read again, and refuse only if still below; oracle: `packages/gatehouse/test/gatehouse/heavy_run_disk_test.exs` `testing/FR-1377/S1` to S3 with the `:docker_reclaim` and `:docker_free_bytes` overrides
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/docker_disk.ex -- below the floor nothing is reclaimed
  Caught-by: packages/gatehouse/test/gatehouse/heavy_run_disk_test.exs -- "testing/FR-1377/S1 reclaiming lifts the disk above the floor"
- [x] 2.2 Name the reclaim and `docker_reclaim: false` in the refusal message and in `packages/gatehouse/CHANGELOG.md`; oracle: S2's message assertion
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/docker_disk.ex -- the refusal names neither the reclaim nor `docker_reclaim: false`
  Caught-by: packages/gatehouse/test/gatehouse/heavy_run_disk_test.exs -- "testing/FR-1377/S2 still below the floor after the reclaim"

## 3. Gates

- [x] 3.1 {no-behavior: gate runs; no logic} Run `mix precommit` and `mix openspec.check`; oracle: both exit 0
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
