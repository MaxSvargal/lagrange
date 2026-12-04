## Why

On 2026-11-19 a person's production deploy on the Axonn host rolled back
1.4 s after it started, at phase `build`, with
`{:sandbox_unavailable, ... :no_capacity}`. The one gateway held 5208 MB
reserved of 5459 MB by 15 sandboxes whose real memory was about 2.3 GB.
The deploy failed over a condition the platform tolerates everywhere
else: a sandbox start waits for room (`AwaitCapacity`), a browser run
waits up to 15 minutes (`Placements.admit/3`,
`packages/lagrange_hosting/lib/lagrange/hosting/beam/placements.ex:109`),
but a deploy's build provisions through `Placements.place/2`
(`placements.ex:89`), which refuses at once, and the build's refusal ends
the row `:rolled_back`
(`packages/lagrange_hosting/lib/lagrange/hosting/publish/steps.ex:130`).
The same host held 34 `hosting_records` in `starting` since 2026-09-21
with no placement, which nothing will ever start or fail, and the
operator had no view of reserved against measured memory to see that
reservations, not use, filled the gateway.

## What Changes

- A deploy's build that finds no room waits for it, bounded by the
  admission wait (15 minutes), and the deployment row says it is
  waiting for room on the host while it does.
- A start or a build short of memory makes room at once: the platform
  stops idle on-demand sandboxes of any owner, never visited first and
  then the least recently visited, until it fits, and records each stop
  as an eviction in the sandbox's operation log. Idle paid production
  goes next under `let-idle-production-apps-sleep` (`sandbox/FR-329`).
- A build whose wait runs out ends the deployment `:queued`, not
  `:rolled_back`; the environment keeps serving what it served, and the
  platform admits the same commit again once room appears, unless a
  newer deploy of that environment came first.
- A sandbox record left `starting` past the start's hold with no
  placement and no capacity wait is moved to `failed` with a reason that
  says so.
- The capacity view gives each gateway's reserved and total memory next
  to its latest measured memory.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: adds `sandbox/FR-324` (a build waits for room),
  `sandbox/FR-325` (idle previews of any owner make room), `sandbox/FR-326` (a build
  that never found room is queued and resumes), `sandbox/FR-327` (a start
  stuck with no placement is failed) and `sandbox/FR-328` (reserved
  against measured memory per gateway).

## Non-Goals

- The capacity status item in `lagrange-status`, the wait-by-reservation
  of `room_for?/1`, and the alert on over-reserved gateways: those are
  `catch-landing-failures`.
- Changing how much a placement reserves (`Reservation`, the refit of
  `ffdb906c7`), the gateway's total, or the slice size.
- Waiting for room in a visitor's cold start or a browser run; both
  already wait (`AwaitCapacity`, `admit/3`).
- A second host or moving sandboxes between gateways.
- The product's wording of the waiting and queued states on its deploy
  monitor; the row carries the facts, the product renders them.

## Assumptions

- "Idle" for making room is no request for 10 minutes and no state
  change for 10 minutes, read from `hosting_records.last_request_at`, the
  clock the idle sweep uses; with no fresh activity signal nothing is
  stopped.
- The bound of the build's wait is the existing `:admission_wait_ms`; no
  second knob.
- A resumed deploy is a new deployment row for the same commit; the
  queued row stays as the record of the wait.

## Impact

- `packages/lagrange_hosting/lib/lagrange/hosting/publish/`: the build
  phase waits and makes room; `Steps` ends a run that never found room
  `:queued`.
- `packages/lagrange_hosting/lib/lagrange/hosting/deployment.ex`: a
  `:queued` terminal state, `waiting_since` and `wait_detail`, and a
  `wait_for_room` action.
- `packages/lagrange_hosting/lib/lagrange/hosting/beam/eviction.ex`: the
  room maker, called from `Placements` when a reservation is refused and
  from `AwaitCapacity`; the idle sweep's freshness check shared with it.
- `packages/lagrange_hosting/lib/lagrange/hosting/workers/`: a worker that
  re-admits a queued deploy.
- `packages/lagrange_hosting/lib/lagrange/hosting/stranded_sandboxes.ex`:
  the reap before the count.
- `packages/lagrange_hosting/lib/lagrange/hosting/beam/capacity.ex`: the
  measured reading per gateway.
- One migration on `hosting_deployments` (two nullable columns).

## Consumers

- Axonn: `apps/axonn_web/lib/axonn_web/live/deploy_monitor_live.ex`
  renders the deployment row's state; it gets a sentence for `:queued`
  and shows `wait_detail` while `waiting_since` is set.
  Cost: two nullable columns and one state on a row it already reads.
  Escape hatch: a monitor that ignores the new fields shows `building`
  for the wait and the state name for `:queued`, as for any unknown
  state today.
- Axonn admin: `apps/axonn_admin/lib/axonn_admin_web/product/gateway_live.ex`
  shows the capacity view; it gets a measured column beside "Memory
  reserved". Reelsberry runs no hosting and is unaffected.
  Cost: two keys on each gateway measure. Escape hatch: the page leaves
  the column out.
