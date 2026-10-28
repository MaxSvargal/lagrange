## Context

The guard cannot say which key resolved: by the time it runs, the product's
`runtime.exs` has already mapped its env var onto the config key. The config
key is the only name the framework knows.

## Decisions

- **Name the config key, not an env var.** Alternative: drop the hint.
  Rejected: the operator then has no fix.
- **Add the clause; keep the event type.** `webhooks/FR-002` requires it
  subscribable, and runs emit it (`artifacts.ex:474`).
- **Stale rows are reported, not raised.** `package_surface` is report-only
  (`check_with` prints "reported:"); a blocking stale-row check would block a
  commit over noise.

## Reuse record

- `Lagrange.Engine.EventCatalogue.data/1`: reused for the payload.
- `Gatehouse.PackageSurface.problems/2` (`package_surface.ex:601-631`):
  extended with the inverse comparison rather than a new step.
- `gatehouse.api`: not involved; it already guards snapshot rows.

## Enforcement

A test keyed `webhooks/FR-002` asserts `artifact.recorded` is delivered to a
subscriber. The gatehouse test asserts a vanished module's row is reported.

## Risks / Trade-offs

- [A subscriber that relied on not receiving `artifact.recorded`] → none
  can: it subscribed to it.
