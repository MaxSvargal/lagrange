## Why

The dev loop host ran out of database connections. MEASURED 2026-11-13
on the loop host, read-only: PostgreSQL 18 with `max_connections` 400
held 340 idle sessions of the loop owner on its loop database, and a
product's prepush refused with "not enough PostgreSQL connections: 6
of 400 free, need 16". About 34 `mix lagrange.loop` processes (32 runs
and 2 watches) held 10 sessions each, and none named itself: every
`application_name` was empty.

From the code:

- `Lagrange.Loop.Repo.init/2` merged `pool_size: 4` under the
  configuration it was given. Ecto's repository supervisor puts its
  own default `pool_size: 10` into that configuration before `init/2`
  runs, so the 4 never applied and every loop process held 10.
- `mix lagrange.loop` started the repository with no start options,
  so nothing named the process to the database.
- The loop host's cluster has no connection budget and no limit:
  nothing stops the loop from taking the connections the gates'
  databases need.

## What Changes

- A loop process starts the loop database with a pool sized for its
  role, two for a run, four for the watch, two for a one-off command
  (`coding-loop/FR-387`), and an `application_name` naming it
  (`coding-loop/FR-388`).
- A loop host's declaration is refused before any command runs when
  the loop cluster's connection budget does not fit its
  `max_connections` less a reserve, naming every figure
  (`deployment/FR-376`).
- The databases role gives the loop database a `CONNECTION LIMIT`
  equal to the loop's share of that budget, and the loop owner an
  `idle_session_timeout` (`deployment/FR-377`). A cluster the converge
  creates gets `max_connections` from the same variable the budget
  reads.

## Non-Goals

- A gate that waits for free connections with a deadline instead of
  failing at once. The check that refused lives in a product's test
  database preflight, so that change is the product's; see
  Consumers.
- Raising the `max_connections` of a cluster the converge found and
  did not create. Its owner's setting stands; the inventory declares it.
- A pooler in front of the loop database.
- Converging any host. The landing and the host steps are the
  orchestrator's.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-387` and `coding-loop/FR-388`.
- `deployment`: adds `deployment/FR-376` and `deployment/FR-377`.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Repo` (the dead
  `pool_size` default removed) and `mix lagrange.loop` (the repository
  child it starts, also for `setup`'s migrations).
- `lagrange_host`: `LagrangeHost.LoopConnections` (new), called from
  the inventory's loop rows check; the databases role's defaults,
  `loop_find.yml` and `loop_roles.yml`.
- Inventory: new optional variables `lagrange_loop_db_max_connections`,
  `lagrange_loop_db_reserve`, `lagrange_loop_db_run_pool`,
  `lagrange_loop_db_watch_pool`, `lagrange_loop_db_commands`,
  `lagrange_loop_db_account_turns`, `lagrange_loop_db_gate_need`,
  `lagrange_loop_db_conn_limit` and
  `lagrange_loop_db_idle_session_timeout`.
- A host whose inventory does not fit is refused at load. The dev
  host fits once it declares `lagrange_loop_db_max_connections: 400`.

## Assumptions

- A loop host's gates connect to their own test databases on the loop
  cluster as the account that runs them, which is also a loop account.
  So the limit is on the loop database, not on the role.
- What a loop process holds is what this change's code starts; an
  inventory that runs an older loop release can declare its pool with
  `lagrange_loop_db_run_pool` and `lagrange_loop_db_watch_pool`.
- An account row without `turns` runs at most 16 loops at once.

## Consumers

- `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`, every loop run and watch on the
  dev loop host, for Lagrange and RESHER: each run holds 2
  connections instead of 10, and the watch 4.
  Cost: a run whose heartbeat and a write overlap a third query waits
  for a connection.
  Escape hatch: `lagrange_loop_db_run_pool` and
  `lagrange_loop_db_watch_pool` declare a larger pool to the budget;
  the code's pool changes in `mix lagrange.loop`'s `repo_child/2`.
- `packages/lagrange_host/priv/ansible/roles/databases/tasks/loop_roles.yml`,
  for RESHER's prepush and gates on that host: they keep the cluster's
  connections outside the loop database's limit.
  Cost: none.
  Follow-up there: its test database preflight (`mix resher.test.db
  --preflight`) refuses at once when too few connections are free; it
  should wait for them with a deadline, as the heavy-run queue waits
  for a seat.
