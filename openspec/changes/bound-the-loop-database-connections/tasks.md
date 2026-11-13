## 1. The loop's pool and name (`coding-loop/FR-387`, `coding-loop/FR-388`)

- [x] 1.1 Write `coding-loop/FR-387/S1`, `S2` and `coding-loop/FR-388/S1`
  first in `packages/lagrange_loop/test/lagrange/loop/repo_holders_test.exs`;
  red on `main`, where every process holds Ecto's ten. Then add
  the repository child's start options to `mix lagrange.loop`
  (`repo_child/2`), used also for `setup`, by design D1 to
  D3. Verify: the test file passes, 4 tests.
  Fault-injection: `repo_child/2` gives no `pool_size`, so the
  process holds Ecto's default; S1, S2 and the long-name test saw 6
  backends, 1 of 4 passed.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/repo_holders_test.exs`
  (`coding-loop/FR-387/S1`, `S2`).
  Fault-injection: the run's name drops the loop id; FR-388/S1 read
  `lagrange-loop:run:close-the-gap`.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/repo_holders_test.exs`
  (`coding-loop/FR-388/S1`).

## 2. The budget at load (`deployment/FR-376`)

- [x] 2.1 Write `deployment/FR-376/S1` to `S3` first in
  `packages/lagrange_host/test/loop_connections_test.exs`; red with no
  budget. Then add `LagrangeHost.LoopConnections` and the databases
  role's defaults, and call its check from the inventory's loop rows
  by design D4. Verify: the test file passes, 5 tests.
  Fault-injection: the inventory does not call the check; S1's and
  S2's refusals did not come, 3 of 5 passed.
  Caught-by: `packages/lagrange_host/test/loop_connections_test.exs`
  (`deployment/FR-376/S1`, `S2`).
  Fault-injection: a staging without `POOL_SIZE` counts 0; S3 failed.
  Caught-by: `packages/lagrange_host/test/loop_connections_test.exs`
  (`deployment/FR-376/S3`).

## 3. The limit in the role (`deployment/FR-377`)

- [x] 3.1 Write `deployment/FR-377/S1` first in
  `packages/lagrange_host/test/loop_host_roles_test.exs`; red with no
  limit. Then give `loop_roles.yml` the database's `conn_limit` and the
  role's `idle_session_timeout`, and `loop_find.yml` the
  `max_connections` variable, by design D5 and D6. Verify: the test
  file passes with `--include local_play`, 4 tests.
  Fault-injection: `loop_roles.yml` sets no `conn_limit`; both FR-377
  tests failed, 2 of 4 passed.
  Caught-by: `packages/lagrange_host/test/loop_host_roles_test.exs`
  (`deployment/FR-377/S1`).
  Fault-injection: the limit counts a watching row without a checkout;
  the dev rows counted three watches, 3 of 4 passed.
  Caught-by: `packages/lagrange_host/test/loop_host_roles_test.exs`
  (`deployment/FR-377/S1`).

## 4. Close

- [ ] 4.1 Run `mix precommit`, `openspec validate
  bound-the-loop-database-connections --strict`, `mix
  gatehouse.openspec.ids` and `mix gatehouse.openspec.check`. Done when
  all are green.
  {no-behavior: a gate run}
