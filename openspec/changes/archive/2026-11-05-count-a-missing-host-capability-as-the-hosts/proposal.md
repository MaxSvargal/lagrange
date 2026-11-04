## Why

A start that ExSandbox refuses because a host capability is unavailable is recorded as `:resource_cap`, the cause that names a tenant over its own limit. The repair passes start again only a host cause (`sandbox/FR-296`), so such a sandbox stays `failed` after the host recovers. On Axonn's production host, 14 sandboxes refused on Oct 28 and Nov 2–3, while bubblewrap could not create namespaces, were still down with bubblewrap working again: every visitor got the 503 page and every hit logged an error.

## What Changes

- `Provision.classify/1` files a refused host capability (`capability_unavailable`) and a host with no room (`:no_capacity`) under `:mechanism_error`, a host cause, and keeps the refusal's text as the detail. `:resource_cap` keeps meaning a tenant over its own cap.
- Boot recovery refiles the `failed` records an older release recorded as `:resource_cap` with a `capability_unavailable` detail, so the request-path drift repair, `relaunch_report(true)` and the neighbour relaunch start them again.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: adds `sandbox/FR-302`, a start refused for a host capability is the host's failure.

## Non-Goals

- No new failure cause. The closed set is shared by the registry and the operation log, and no caller has to tell a missing capability from another host fault; the detail names it.
- No relaunch from boot recovery itself. The existing repair passes start the refiled records.
- No change to how many times an owed start is retried.

## Impact

`packages/lagrange_hosting/lib/lagrange/hosting/provision.ex` (classification), `workers/cold_start_worker.ex` (`refile_host_refusals/0`, new and internal) and `boot_recovery.ex` (calls it). Operation records for a provision refused with `:no_capacity` now read `:mechanism_error`.

## Consumers

- Axonn: `apps/axonn_web/lib/axonn_web/plugs/cold_start.ex` reads `ColdStartWorker.host_causes()` to decide that a `failed` record is drift, and `apps/axonn/lib/axonn/release.ex` runs `relaunch_report/1` as `relaunch_failed_sandboxes/1`.
- Any product that runs `Lagrange.Hosting.BootRecovery` gets the refile at its next boot.

Cost: no public function; one filtered read of `failed` records at each boot.
Escape hatch: a product can call `relaunch_report(true)` after refiling by its own query, as before.
