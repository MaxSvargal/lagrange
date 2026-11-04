## Why

When the reconciler cannot write routes to the proxy, every pass logs an error and nothing else learns of it. A product's previews then serve the cold-start page for as long as the fault lasts. Axonn's development edge lost its admin bridge for five days, and each preview card in its canvas showed a loader for that whole time, because no caller could ask the reconciler whether its passes were working.

## What Changes

- `CaddyReconciler.status/0,1` answers at once with the last finished pass: whether it wrote the route set, when it finished, and since when passes have been failing. A node with no reconciler answers `:no_router`.
- No change to what a pass writes, when it runs, or what it logs.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting-routing`: adds `routing/FR-061`, the reconciler's last pass can be read.

## Non-Goals

- No health endpoint or alert rule reads the status. `LagrangeWeb.Plugs.Health` answers the load balancer, and failing it on routing would take a serving platform out.
- No restart of whatever connects the reconciler to the proxy. That belongs to the host or the product's development setup.

## Impact

`packages/lagrange_hosting/lib/lagrange/hosting/routing/caddy_reconciler.ex` gains one function and keeps the outcome of the last pass in its state. No callers change.

## Consumers

- Axonn: `apps/axonn_web/lib/axonn_web/plugs/cold_start.ex` asks for a pass when a running sandbox has no route, and its canvas states why a built page's preview is missing.
- Axonn development: reads the status on the reconciler's interval and restarts the edge's admin bridge when passes fail.

Cost: one public function, `status/0,1`, and one map in the reconciler's state.
Escape hatch: a product reads `[:lagrange, :routing, :caddy, :reconciled]` telemetry, as before.
