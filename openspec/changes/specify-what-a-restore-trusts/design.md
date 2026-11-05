## Context

`Lagrange.Hosting.StoreSnapshot` is the ledger of captures of a hosted
application's store; `Lagrange.Hosting.StoreSnapshots` captures with
`pg_dump`, restores and reaps. `Workers.DeploymentWorker.migrate/1` takes a
`:pre_migrate` capture before it applies a migration. The tests are
`test/lagrange/hosting/store_snapshots_test.exs` and
`test/lagrange/hosting/workers/deployment_snapshot_gate_test.exs`; both
need a PostgreSQL cluster (`machine_global`, `shares: [:pg_cluster]`).

## Goals / Non-Goals

Goals: state what an operator or a tenant can observe of capture, restore
and retention, and link each scenario to the existing tests. Non-goals:
change behaviour.

## Decisions

### D1. The row, not the file, is what the rules name

A restore trusts the ledger row's state, size and digest, so the
requirements speak of a completed capture and its recorded digest, not of
files on disk.

### D2. The publish gate sits here, not with publish

FR-006 is one rule about snapshots that a publish obeys. The publish group
in the residue list will cite it rather than restate it.

## Risks / Trade-offs

- The tests run only where a PostgreSQL cluster is available. Mitigation:
  the scenario links still resolve statically; the run tier is unchanged.

## Migration Plan

None.

## Open Questions

None.
