## Why

`mix precommit --all` under `MIX_ENV=dev` ends the `source_rules` step
with `:product under :lagrange_kernel is not set`. The telemetry rule
loads `Lagrange.Observability.Catalog` from the `telemetry_declared`
row and calls `events/0`, which derived an event family per
declaration of the running product through
`Lagrange.Observability.Declarations.queues/0` and
`Lagrange.Config.product_app/0`. A gate has no configured product, so
the crash hides every other finding of the step.

## What Changes

- `Lagrange.Observability.Catalog.events/0` lists the platform's own
  events and reads no product configuration (`testing/FR-1171`).
- The events of the running product's declarations move to
  `Catalog.derived_events/0`, which needs the product.

## Non-Goals

- Turning a raising `events/0` into a finding
  (`name-the-load-flakes-and-fix-them-at-their-causes`, task 1.2).
- Any change to `Declarations`, `QueueDepth` or the metrics list.

## Impact

- `packages/lagrange_observability/lib/lagrange/observability/catalog.ex`
  and its tests.
- Capability: `testing`.

## Consumers

- `packages/gatehouse/lib/gatehouse/source_rules/telemetry.ex`, through
  the `telemetry_declared` row of `ops/seams.exs`: it now sees the
  platform events only. A call site that matches only a derived family
  would be reported; none does today.
- `packages/lagrange_observability/test/lagrange/observability/metrics_test.exs`
  adds `derived_events/0` to the events it compares metrics with.
  Cost: none; the metrics list is unchanged.
  Escape hatch: `Catalog.derived_events/0` returns the old full list.
