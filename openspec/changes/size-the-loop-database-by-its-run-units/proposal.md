## Why

The loop database's connection limit counts Claude turns, not the processes that hold connections, so a busy loop host runs out of loop connections while its account still has turns to spare. The databases role renders `lagrange_loop_db_conn_limit` as the sum of each account's turns times `lagrange_loop_db_run_pool` (2), plus watches times 4, plus 16 for commands (`packages/lagrange_host/priv/ansible/roles/databases/defaults/main.yml:32`, `deployment/FR-377`); on dev1 that gave 48. A run unit and an answer (delivery) unit each hold a pool of 2 whatever turns they use, and a CLI process that cannot get a connection dies with a `DBConnection` timeout instead of waiting its turn (MEASURED 2026-11-22 on dev1, 16 cores).

## Evidence

- 2026-11-22, dev1: the loop database sat at 48 of 48 connections from about 09:00 to 13:18. In that window 15 to 24 run and answer units were live, each holding 2 pooled connections.
- In the same window `mix lagrange.loop` CLI calls waited up to 10 minutes for a connection or died with `DBConnection` timeouts, and the Ecto migration lock taken by `mix lagrange.loop setup` failed.
- The orchestrator set `lagrange_loop_db_conn_limit: 160` in dev1's host inventory as a stopgap. That raises the cap by hand; the formula still renders 48 for the same rows on the next host.
- `LagrangeHost.LoopConnections` (`packages/lagrange_host/lib/lagrange_host/loop_connections.ex`) counts the same turns-based figure for the cluster budget of `deployment/FR-376`, so the budget check passes a host whose loop database is already too small.

## What Changes

- **The limit counts run units.** The loop database's limit becomes (run units + answer units) x the run pool, plus watching repositories x the watch pool, plus the one-off commands' share. Run units are the accounts' turns, the most loop runs at once; answer units are each watching repository's `answers`, the most deliveries its watch runs at once. The role and `LoopConnections.budget/2` keep one formula and the role test keeps asserting they agree (`deployment/FR-377`, modified; `deployment/FR-376`, modified).
- **The watch holds deliveries to its share.** A watch starts a delivery only while fewer than `answers` of its deliveries run, so the units the limit counts are the units that run (`coding-loop/FR-733`).
- **A CLI process waits for a connection instead of dying** (`coding-loop/FR-734`). A `mix lagrange.loop` command that finds the loop database at its limit waits in a queue with backoff and prints, within 10 seconds and then every 60 seconds, that it waits for a loop database connection and how long it has waited, then runs once a connection frees. It ends with a named error only past a bound (10 minutes), never with a raw `DBConnection` timeout.
- **Setup's migration lock waits the same way** (`coding-loop/FR-735`). `mix lagrange.loop setup` retries the migration lock under the same queue instead of failing the converge step.

## Non-Goals

- Raising `max_connections` of the cluster or changing the gates' share.
- Changing the run pool size of 2; it stays measured by `bound-the-loop-database-connections`.
- Removing the inventory override `lagrange_loop_db_conn_limit`; it stays an escape hatch.

## Capabilities

### Modified Capabilities

- `loop-watch`: the watch runs at most the profile's `answers` deliveries at once.
- `loop-host`: `deployment/FR-376` and `deployment/FR-377` count run units instead of turns.
- `loop-resources`: `coding-loop/FR-734` and `coding-loop/FR-735`, a loop command and setup's migration wait for a loop database connection with a bound and a message.

## Decisions

Each answer below is the orchestrator's pick under the person's standing grant 13, 2026-11-22.

- **The answer units' share is read from the host profile.** The owner row's `answers` gives the most deliveries one watch runs at once, and the role counts it per watching repository; `lagrange_loop_db_answer_units` (default 4) is the figure for a row that sets none.
- **A CLI wait is bounded at 10 minutes.** Past it the command ends with a named error that says how long it waited; it never waits without end.

## Metric

- Loop database at its limit on dev1: 48 of 48 for about 4 hours on 2026-11-22 (MEASURED 2026-11-22). Target: the rendered limit is at least (live run units + answer units) x 2 + watches x 4 + 16 at every converge, and 0 hours at the limit with work waiting.
- `mix lagrange.loop` calls ending with a raw `DBConnection` timeout: several per hour on dev1 on 2026-11-22. Target 0; a wait past 10 minutes ends with the named error.

## Impact

- `lagrange_host`: the databases role's `lagrange_loop_db_conn_limit` default and `lagrange_loop_db_answer_units`, `LagrangeHost.LoopConnections.budget/2` and `check/2`, the host profile template's `answers` key, `loop_connections_test.exs` and `loop_host_roles_test.exs`.
- `lagrange_loop`: `Lagrange.Loop.HostProfile` (the `answers` key), `Lagrange.Loop.Watch` (deliveries capped at `answers`), the loop repo's connection checkout used by `mix lagrange.loop` commands and `setup`'s migration step.
