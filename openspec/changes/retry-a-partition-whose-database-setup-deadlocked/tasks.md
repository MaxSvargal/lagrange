## 1. Rerun a partition that failed its setup (target: 0 setup deadlocks read as a tree red)

- [ ] 1.1 Test first: `testing/FR-1607/S1` to `S3` in `packages/gatehouse/test/gatehouse/tests/lanes_setup_retry_test.exs`, then the rerun in `packages/gatehouse/lib/gatehouse/tests/lanes.ex` beside `retry_failures`. Verify: `mix test packages/gatehouse/test/gatehouse/tests/lanes_setup_retry_test.exs` green on 178. Fault-injection plan: a stub partition log with 40P01 and no test line; drop the "no test ran" condition and S2 fails; widen the SQLSTATE list to any code and S3 fails; allow a second rerun and S3 fails. {tier: standard}

## 2. Lock the cluster-wide setup steps (target: 0 SQLSTATE 40P01 in 8 concurrent setups)

- [ ] 2.1 Test first: `testing/FR-1608/S1`, `S2` in `packages/lagrange_test_kit/test/lagrange_test_kit/database_cluster_lock_test.exs` against a real server (`:local_play`), then the lock around `upsert_role`, the clone's `CREATE DATABASE`, `REVOKE` and `GRANT CONNECT` in `packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex`. Verify: the test on a host with the test server. Fault-injection plan: remove the lock and S1 fails with 40P01 in a loop of 8 setups; take the lock without `after` release and S2 hangs. {tier: standard}

## 3. Gates

- [ ] 3.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate retry-a-partition-whose-database-setup-deadlocked --strict` and one 178 `lagrange-lane-gate lagrange precommit`; record the setup time with and without the lock in design.md, `## Evidence`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
