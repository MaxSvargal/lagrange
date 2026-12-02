## 1. Upgrade pushed-ref check

- [x] 1.1 Add `platform/FR-278/S1` to `packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_pushed_ref_test.exs`, running the task in a child `mix` process with the redirect in `env:`; oracle: the test fails with `d21aba33d` reverted

## 2. Docker reclaim

- [ ] 2.1 In `Gatehouse.HeavyRun.DockerDisk.check!/1`, below the floor and unless `docker_reclaim: false`, run the three prune commands, print the freed space, read again, and refuse only if still below; oracle: `packages/gatehouse/test/gatehouse/heavy_run_disk_test.exs` `testing/FR-1377/S1` to S3 with the `:docker_reclaim` and `:docker_free_bytes` overrides
- [ ] 2.2 Name the reclaim and `docker_reclaim: false` in the refusal message and in `packages/gatehouse/CHANGELOG.md`; oracle: S2's message assertion

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `mix openspec.check`; oracle: both exit 0
