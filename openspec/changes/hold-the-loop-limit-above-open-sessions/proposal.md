## Why

Incident 2026-11-14. Converging the dev loop host onto the code of
`deployment/FR-377` set `CONNECTION LIMIT 88` on `lagrange_loop_dev1`
(32 turns x run pool 2, 2 watches x 4, 16 for commands). Loop runs
started before the converge, on the old code, each held a pool of ten:
240 idle sessions were open. After the loop units restarted, every
new connection failed with `53300 too_many_connections` and
`mix lagrange.loop resume` crashed. The limit was raised to 270 by
hand.

The risk was written in `bound-the-loop-database-connections`
(design, Risks) as a host step order. A step order is not a guard: the
role itself must never lock out the sessions that need to come back.

## What Changes

- The databases role counts the sessions open on the loop database and
  sets its `CONNECTION LIMIT` to the larger of the computed figure and
  that count plus the reserve (`deployment/FR-379`).
- When the limit is held above the computed figure, the converge prints
  one line saying so and that the limit drops to the computed figure on
  a later converge, once the old sessions end.
- `LagrangeHost.LoopConnections` gives the same figure
  (`transition_limit/3`, and `budget/2` with the open sessions), so the
  budget counts what the role sets.

## Non-Goals

- Closing the old sessions. They end when their processes do.
- A budget refusal at load for open sessions: load reads the
  inventory, not the cluster.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-379`, which bounds `deployment/FR-377` from below.

## Impact

- `lagrange_host`: the databases role's `loop_roles.yml` (a
  `postgresql_query` and the limit it feeds) and
  `LagrangeHost.LoopConnections`.
- A converge now needs the loop owner to read `pg_stat_activity` as
  `postgres`, which it already runs as.

## Consumers

- `packages/lagrange_host/priv/ansible/roles/databases/tasks/loop_roles.yml`,
  every loop host converge. Cost: while old sessions are open the loop
  database's limit is higher than the budget's figure, so the gates'
  databases have fewer connections until the next converge. Escape
  hatch: end the old loop processes and converge again.
