## Context

`DataStore` builds DDL from an identifier checked by a regex because DDL
cannot be parameterised. `ReapStorage` compares the sandbox cluster's
databases and roles with the registry and reaps what no sandbox claims.
`split-the-database-owner-from-the-app-role` (approved) already defines
an owner and an application role for a product's own repo.

Reuse record: `DataStore`'s create and drop with its identifier check,
`ReapStorage`'s grace and retention, the owner and app role split and
its advisory-lock grant, `Ecto.Migrator`. New: one identifier prefix,
one claim source, one pool registry.

## Decisions

### D1 `env_<id>` beside `sandbox_<id>`

The identifier regex widens to `^(sandbox|env)_[0-9a-f_]{8,60}$`; the
prefix says who claims it. Alternative: a random name stored on the
environment (rejected: `ReapStorage` could not tell a store's owner
from its name, and an orphan report would need a join for every row).

### D2 Claims by prefix

`ReapStorage.inventory/1` reads live environments next to live
sandboxes; an `env_` store is claimed when its environment exists. An
environment deleted moves its store to the same grace and retention as
a sandbox's. `sandbox/FR-268` stays true for `sandbox_` stores.

### D3 Two roles, DDL only through the migrator

`env_<id>_migrator` owns the database and schema and runs migrations;
`env_<id>` is the row role with DML granted on all tables and
sequences, and `ALTER DEFAULT PRIVILEGES` for future ones. The deploy's
migrate phase connects as the migrator; the application gets only the
row role. The platform's role on the store has `statement_timeout =
'15s'` and `CONNECTION LIMIT 5`. Alternative: one role with
`REVOKE CREATE` after migrations (rejected: the next migration needs it
back, and a run-time path could regain it).

### D4 Pools by first use

A `Registry` keyed by environment, with a `DynamicSupervisor` of
`Postgrex` pools of size 2. A pool starts on first checkout and stops
after 10 minutes with no checkout. Alternative: a pool per environment
at boot (rejected: a host with hundreds of quiet sites would hold
hundreds of idle connections).

## Risks

- A store created before this change keeps one role. Only new
  environment stores get the split; sandboxes are unchanged.
- A first request after idle pays a connection setup, about 10 ms on the
  same host.

## Open questions

None.
