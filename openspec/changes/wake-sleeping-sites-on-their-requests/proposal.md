## Why

`Lagrange.Hosting.Beam.Eviction.rewarm/0`
(`packages/lagrange_hosting/lib/lagrange/hosting/beam/eviction.ex:117`) starts
every evicted always-running sandbox again as soon as a gateway has room,
whether or not anyone visited it. A re-warmed site nobody visits holds its
memory until the next start short of room evicts it first, and the next
round starts it again: memory and starts spent on sites nobody uses.

A webhook to a sleeping site is held up to 8 s by
`Lagrange.Hosting.Web.ColdStart`
(`packages/lagrange_hosting/lib/lagrange/hosting/web/cold_start.ex:41`) and
then gets a `307` to the same URL or a `503`. Most webhook senders follow no
redirect and many retry a `503` late or never, so a webhook that wakes a
site is lost or delayed.

The operator decided on 2026-11-28 (in chat, given in Russian, recorded here
in English): "Why keep them running all the time? That is pointless. Cache the
pages, use the cold start; we can try to make the cold start faster. What
matters is that webhooks do not fail on a timeout and keep working."

## What Changes

- **A re-warm starts only a recently visited site (`sandbox/FR-347`).** The
  sampling round queues an owed start for an evicted always-running sandbox
  only when it had a request within the last 24 hours
  (`LAGRANGE_REWARM_VISITED_WITHIN_HOURS`); any other stays stopped until its
  next request, which the snapshot (`sandbox/FR-331`) and the held wake
  (`sandbox/FR-332`) answer. This narrows `sandbox/FR-336`.
- **A held request is answered by the application itself
  (`sandbox/FR-348`).** A request that is not a cookie-less `GET`/`HEAD`
  (a webhook, an API call, a form post) is held while the sandbox wakes, up to
  25 s for a request without a browser `Accept: text/html`, and once the
  sandbox answers it is forwarded to it with its method, headers and body; the
  sender gets the application's own status and body, never a redirect. Past
  the bound it gets `503` with `Retry-After`, as now.
- **The wake is measured, then made faster (`sandbox/FR-349`).** The wake
  telemetry and percentiles of `let-idle-production-apps-sleep` (its tasks
  2.1 to 2.3) come first; the slowest measured step is then shortened, and
  the p95 wake of a manifest-free Phoenix site is held under the 25 s webhook
  bound.

## Capabilities

### Modified Capabilities

- `hosting`: adds `sandbox/FR-347`, `sandbox/FR-348` and `sandbox/FR-349`.

## Impact

`packages/lagrange_hosting/lib/lagrange/hosting/beam/eviction.ex`,
`packages/lagrange_hosting/lib/lagrange/hosting/web/cold_start.ex`, the wake
telemetry, and their tests. Axonn picks it up with its next Lagrange pin.

## Consumers

- Axonn: `apps/axonn_web/lib/axonn_web/endpoint.ex` mounts the cold start
  plug through hosting's `endpoint_plugs/0`, so its tenants' sites take
  both changes with the pin and no call change.
- The tenant apps the platform hosts: a webhook to a sleeping app reaches
  the app's own handler with its method, headers and body, with no change
  in the app.

Cost: none beyond the pin bump; no migration.

Escape hatch: `LAGRANGE_REWARM_VISITED_WITHIN_HOURS=0` turns the window
off and re-warms every evicted site as before; `webhook_hold_ms: 0` keeps
the old 8 s hold and its `307`.
