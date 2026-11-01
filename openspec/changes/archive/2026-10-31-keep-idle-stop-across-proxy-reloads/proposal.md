## Why

Caddy resets `caddy_http_requests_total` when it loads a changed configuration, and the scrape worker refuses any pass whose counter went down or whose metric is absent. So each sandbox start or stop costs the idle sweep a pass. The reconciler also posts on its five-minute timer whether anything moved.

## What Changes

- `CaddyClient.replace_routes/2` sends no write for a configuration equal to the one it read, and takes `before_write:`.
- `RequestActivityScrapeWorker.pass_before_reload/0` runs a pass right before a write. It is marked once the write succeeds; the next pass counts from zero and is authoritative.
- `CaddyReconciler` runs that pass when it is enabled. A pass that fails is logged and the write goes on.

## Non-Goals

Telling a proxy restart apart from any other unexplained reset. Changing the reconciler's timer or the shape of the route set. The production reading stays with the operator in the product's change.

## Capabilities

### Modified Capabilities

- `hosting-routing`: `routing/FR-060` and `routing/FR-051`.
