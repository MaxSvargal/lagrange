## Why

On 2026-11-19 Axonn's production run `01a1eeea-d03c-7094-b24f-7556f404fe08` built a to-do list, proved it and did not release it. Three platform waits sat on the build path:

- **A flow step blocks its parent.** `Lagrange.Engine.Flow.Runner.start_child` admits the child and then calls `Engine.wait_run!` (`packages/lagrange_engine/lib/lagrange/engine/flow/runner.ex:1220`). A product cannot start work beside a gate the person holds open. Axonn wants its backend built while the person chooses a design (Axonn change `build-the-backend-while-the-design-runs`).
- **A browser reserves its whole cap.** `Lagrange.Hosting.Beam.Placements.admit/3` reserves `min(reservation_mb, total)` (`packages/lagrange_hosting/lib/lagrange/hosting/beam/placements.ex:103`), and a sandbox with no environment, such as a browser, reserves its cap of 3072 MB. The gateway had 4415 of 4600 MB taken, so the capture waited 15 minutes (`:admission_wait_ms`) and took nothing.
- **A publish with no room rolls back.** Deployment `01a1f330` failed its build phase with `{:sandbox_unavailable, :no_capacity}` (`Lagrange.Hosting.Interface`) and was rolled back, so the release never happened. Nothing retried it.
- **Starts nobody waits for stay queued.** At 10:37 UTC 33 records on that host were `starting`, each with a scheduled `Lagrange.Hosting.Workers.AwaitCapacity` job and no placement: 27 development previews and 6 on-demand production applications, created between 2026-09-21 and 2026-11-17. They hold no memory, but they never leave the queue, and every released placement wakes all of them.

## What Changes

- **A flow step can start its child detached and join it later** (`engine/FR-607`). `flow(..., detached: true, joins_at: step)` admits the child and goes on. The step named by `joins_at` reads the child's outcome and never waits on a running child: a child still running is cancelled, and its last recorded result stands. Signals that the parent receives while the child runs are forwarded to it, when the step names them in `forwards:`. A child's failure never fails the parent.
- **A publish that finds no room waits for it** (`sandbox/FR-321`). The build phase, on `no_capacity`, enters `awaiting_capacity` and is retried by `Lagrange.Hosting.Workers.AwaitCapacity` for up to a configured deadline (30 minutes by default). It goes on when room appears and fails `no_capacity` at the deadline. The serving version keeps serving the whole time. A cancel ends it with `cancelled`.
- **A browser reserves what it uses** (`sandbox/FR-322`). A sandbox with no environment reserves its measured p95 (`Lagrange.Hosting.Beam.Reservation.amount_mb`) like any other, with the same floor and cap, and its cap only while it has no readings.
- **A queued start nobody asked for again is withdrawn** (`sandbox/FR-323`). A record `starting` for longer than a configured bound (15 minutes by default), that no request reached in that time or that has no start job, is set `stopped` with the reason `start_withdrawn`, and its wait is cancelled. A visitor's next request starts it again under `sandbox/FR-313`.

## Non-Goals

- No change to `sandbox/FR-313`'s admission order, its bound or its memory floor.
- No change to the pressure limit (`@pressure_limit`) or the launch limit.
- Flow steps without `detached:` behave exactly as today.
- No gateway sizing. The total is the operator's.

## Metric

- Captures that waited longer than 20 s in Axonn's production: on 2026-11-19 one waited 15 minutes. Target: 0, after Axonn passes its own 20 s wait.
- Deployments that ended `no_capacity` with no wait: 1 on 2026-11-19. Target: 0. Every one waits first.
- Records `starting` for longer than 15 minutes with no request in that time: 33 on 2026-11-19. Target: 0.

## Risks and decided questions

- **Q1. What does a detached child see when the parent ends first?** The parent's end cancels it, with the reason `parent_ended`, as a cancelled parent cancels its blocking child today.
- **Q2. Can a p95 reservation starve a browser that spikes?** The placement's lease and the memory stall check (`sandbox/FR-300`) still apply. A browser that goes over its reservation is accounted the same way as any sandbox. The cap stays the hard limit.
- **Q3. Is `start_withdrawn` a failure?** No. The record is `stopped`, never the tenant's fault, so a visitor's next start is not refused.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `engine`: adds `engine/FR-607`.
- `hosting`: adds `sandbox/FR-321`, `sandbox/FR-322` and `sandbox/FR-323`.

## Impact

- `packages/lagrange_engine/lib/lagrange/engine/flow/runner.ex`: `start_child` and the join, and the flow DSL's `detached`, `joins_at` and `forwards` options.
- `packages/lagrange_hosting/lib/lagrange/hosting/deployment/phases.ex` and `workers/await_capacity.ex`: the `awaiting_capacity` phase.
- `packages/lagrange_hosting/lib/lagrange/hosting/beam/placements.ex` and `reservation.ex`: the browser's reservation.
- `packages/lagrange_hosting/lib/lagrange/hosting/boot_recovery.ex` or a periodic sweep beside `Placements.release_dead/0`: the `start_withdrawn` rule.

## Consumers

- Axonn: `apps/axonn/lib/axonn/build/roles/planner.ex` starts its backend lane detached from the planner's `settle` stage and joins it at the coder. Its publish control shows `awaiting_capacity`, and its captures fit on a busy host.
  Cost: one pin bump, plus the studio's status line for the new phase.
  Escape hatch: a flow without `detached:` blocks as today. `config :lagrange_hosting, :deploy_capacity_wait_ms, 0` restores the immediate failure.
- Reelsberry: its publishes wait for room the same way, and its browser captures reserve less.
  Cost: none beyond the pin.
  Escape hatch: the same config.
