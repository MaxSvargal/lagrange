## Why

The loop database's connection limit counts Claude turns, not the processes that hold connections, so a busy loop host runs out of loop connections while its account still has turns to spare. The databases role renders `lagrange_loop_db_conn_limit` as the sum of each account's turns times `lagrange_loop_db_run_pool` (2), plus watches times 4, plus 16 for commands (`packages/lagrange_host/priv/ansible/roles/databases/defaults/main.yml:32`, `deployment/FR-377`); on dev1 that gave 48. A run unit and an answer (delivery) unit each hold a pool of 2 whatever turns they use, and a CLI process that cannot get a connection dies with a `DBConnection` timeout instead of waiting its turn (MEASURED 2026-11-22 on dev1, 16 cores).

## Evidence

- 2026-11-22, dev1: the loop database sat at 48 of 48 connections from about 09:00 to 13:18. In that window 15 to 24 run and answer units were live, each holding 2 pooled connections.
- In the same window `mix lagrange.loop` CLI calls waited up to 10 minutes for a connection or died with `DBConnection` timeouts, and the Ecto migration lock taken by `mix lagrange.loop setup` failed.
- The orchestrator set `lagrange_loop_db_conn_limit: 160` in dev1's host inventory as a stopgap. That raises the cap by hand; the formula still renders 48 for the same rows on the next host.
- `LagrangeHost.LoopConnections` (`packages/lagrange_host/lib/lagrange_host/loop_connections.ex`) counts the same turns-based figure for the cluster budget of `deployment/FR-376`, so the budget check passes a host whose loop database is already too small.

## What Changes

- **The limit counts run units.** The loop database's limit becomes (run slots + answer units) x the run pool, plus watching repositories x the watch pool, plus the one-off commands' share. Run slots are the host profile's pool size per repository; answer units are the most deliveries the watch runs at once. The role and `LoopConnections.budget/1` keep one formula and the role test keeps asserting they agree (`deployment/FR-377`, modified; `deployment/FR-376`, modified).
- **A CLI process waits for a connection instead of dying.** A `mix lagrange.loop` command that finds the loop database at its limit waits in a queue with backoff and prints, within 10 seconds and then every 60 seconds, that it waits and how many sessions are open, then runs once a connection frees. It ends with a named error only past a bound (10 minutes), never with a raw `DBConnection` timeout.
- **Setup's migration lock waits the same way.** `mix lagrange.loop setup` retries the migration lock under the same queue instead of failing the converge step.

## Non-Goals

- Raising `max_connections` of the cluster or changing the gates' share.
- Changing the run pool size of 2; it stays measured by `bound-the-loop-database-connections`.
- Removing the inventory override `lagrange_loop_db_conn_limit`; it stays an escape hatch.

## Capabilities

### Modified Capabilities

- `loop-host`: `deployment/FR-376` and `deployment/FR-377` count run units instead of turns.
- `loop-resources`: a loop command waits for a loop database connection with a bound and a message.

## Open questions for the person

- Should the answer units' share be a declared figure (`lagrange_loop_db_answer_units`) or read from the watch's delivery concurrency in the host profile? Assumed: read from the profile, with the variable as an override.
- Is 10 minutes the right bound for a CLI wait, or should a waiting command never give up while the watch is alive? Assumed: 10 minutes, then a named error.

## Impact

`packages/lagrange_host` (databases role defaults and `loop_roles.yml`, `LagrangeHost.LoopConnections`, `loop_host_roles_test.exs`), `packages/lagrange_loop` (the store's connection checkout in `mix lagrange.loop`, `setup`'s migration step).

## Consumers

- The Lagrange and RESHER loops on dev1, whose CLI calls died with `DBConnection` timeouts on 2026-11-22: they wait and run (`packages/lagrange_host/priv/ansible/roles/databases/defaults/main.yml`).
  Cost: the limit grows with the pool size, about 2 connections per slot.
  Escape hatch: `lagrange_loop_db_conn_limit` in the inventory, as now.
- Axonn's loop on host 217, same role: its limit follows its slots instead of its account's turns (`packages/lagrange_host/lib/lagrange_host/loop_connections.ex`).
  Cost: the same.
  Escape hatch: the same.
