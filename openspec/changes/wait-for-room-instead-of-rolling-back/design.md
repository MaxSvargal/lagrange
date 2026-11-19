## Context

See proposal.md - Why. The evidence of 2026-11-19 on the Axonn production
host: a deploy rolled back 1.4 s after it began, at phase `build`, with
`{:sandbox_unavailable, ... :no_capacity}`. The gateway read
`memory_total_mb` 5459 and 5208 MB reserved by 15 sandboxes: 12
`always_running` at 256 to 377 MB each and 3 on-demand previews, two of
them still holding 768 MB cold-start reservations more than 1.5 h after
they started. Measured memory was about 2.3 GB. The refit of
`ffdb906c7` was not yet deployed there. 34 `hosting_records` had read
`starting` since 2026-09-21 with no placement.

The path today:

- `Publish.Phases.build/1`
  (`packages/lagrange_hosting/lib/lagrange/hosting/publish/phases.ex:104`)
  calls `started_sandbox/1` (`phases.ex:378`), which provisions through
  `Interface.ensure_sandbox_for_environment`. Its error comes back as
  `{:sandbox_unavailable, reason}` (`interface.ex:115`) and becomes
  `{:error, {:build, ...}}` (`phases.ex:119`).
- Provisioning places through `Placements.place/2`
  (`provision.ex:160`, `beam/placements.ex:84`). `place/2` reserves once
  and refuses at once (`defp reserve`, `placements.ex:430`).
- `Steps` ends any failure of `:prove`, `:build` or `:migrate`
  (`@ending`, `publish/steps.ex:24`) through `Cutover.rolled_back`
  (`publish/steps.ex:127`).

Elsewhere the platform already waits. `Placements.admit/3`
(`placements.ex:103`) waits up to `@admission_wait_ms` (15 minutes,
`placements.ex:57`) with a backoff of 500 ms to 10 s (`reserve_local`,
`placements.ex:591`). A start refused for capacity reads `{:ok, :waiting}`
(`hosting/lifecycle.ex:312`) and is queued in `Workers.AwaitCapacity`, which
rechecks every `Placements.recheck_in/1` seconds (`placements.ex:384`).

## Goals / Non-Goals

**Goals:** a deploy never fails because the host is full. It waits,
frees what its own owner left idle, and when that is not enough it is
queued and resumes by itself. Starts that will never run are failed
with a reason, and the operator can see reserved against measured
memory.

**Non-Goals:** see proposal.md. This change does not change how much a
placement reserves; that is the refit and `catch-landing-failures`.

## Decisions

1. **The wait lives in the build phase, not in `place/2`.** A new
   `Lagrange.Hosting.Publish.Room` is called by `Phases.build/1` when
   `started_sandbox/1` returns a no-capacity refusal, or leaves the
   record `:starting` while `Placements.waiting?/1` (`placements.ex:411`)
   is true. It marks the row with the new `wait_for_room` action
   (`waiting_since`, `wait_detail` "waiting for room on the host: needs X
   MB, R of T MB reserved"). It then rechecks `Placements.room_for?/1`
   (`placements.ex:341`) for the target's reservation, with the backoff
   of `reserve_local`, until the `:admission_wait_ms` deadline. When
   there is room it calls `started_sandbox/1` again. `advance` clears
   both fields.
   Alternative: wait inside `place/2` as `admit/3` does. Rejected:
   `place/2` sits inside the provision saga and has no way to report
   progress to the deployment row, and a saga step that blocks for 15
   minutes holds its undo chain open. A race between the recheck and the
   retry is a second refusal, and the loop takes it.
   Enforcement: `sandbox/FR-324` S1 and S2.

2. **Room is measured by the target's reservation.** `room_for?/1`
   already takes a record or megabytes. The room check passes
   `reservation_mb/2` (`placements.ex:449`) of the target environment's
   sandbox through a public `Placements.reservation_for/1`. That is the
   amount `place/2` would reserve, the same rule as `sandbox/FR-320` of
   `catch-landing-failures`.
   Enforcement: `sandbox/FR-324/S1` uses a 768 MB reservation against a
   gateway with less free.

3. **Making room stops only the owner's idle on-demand sandboxes.**
   On the first wait and on each recheck, `Room` asks for idle ids
   scoped to the deploying owner. "Idle" means `last_request_at` older
   than the window, or nil, and `state_changed_at` older than the
   window. The window is `:make_room_idle_ms` in the `Placements` config
   and defaults to 10 minutes. `Room` stops the longest idle one with
   `Lifecycle.stop_sandbox(id, reason: :idle)` (`hosting/lifecycle.ex:44`),
   rechecks room, and repeats.
   The selection reuses `IdleSandboxSweepWorker.idle_sandbox_ids/0`
   (`workers/idle_sandbox_sweep_worker.ex:175`), generalized to take an
   owner and a window. It is guarded by the sweep's `signal_fresh?/0`
   (`idle_sandbox_sweep_worker.ex:86`), made public. The guard applies
   although the sweep itself ships disabled, because stopping on a stale
   activity signal would stop a preview someone is using.
   Never selected: `:always_running` environments, another owner's
   sandboxes, or the deploy's target.
   Enforcement: `sandbox/FR-325` S1 and S2.

4. **A wait that runs out ends `:queued`, not `:rolled_back`.**
   `Deployment` gains a terminal state `:queued`
   (`@terminal_states`, `deployment.ex:37`) and the transition `advance`
   from `:building` to `:queued` (`deployment.ex:99`). `failure_phase` is
   `:build` and `failure_output` names the wait and the megabytes. Nothing
   ran past provisioning, so there is nothing to undo. The pinned
   artifact and the serving sandbox stay as they were.
   `Steps.failed/4` (`publish/steps.ex:127`) routes a `{:no_room, detail}` result
   from the build to `:queued` before the `@ending` clause.
   `Steps.interrupted/2` (`publish/steps.ex:92`) does the same for a building row
   with `waiting_since` set.
   Alternative: keep the row `:building` until room appears. Rejected:
   the walker runs each step with one attempt, and a row in flight blocks
   `admit_once` for the environment, so a person could not deploy again.
   Enforcement: `sandbox/FR-326` S1 and S4.

5. **A queued deploy resumes as a new deployment.**
   `Workers.ResumeQueuedDeployment` is unique per `environment_id`. Its
   args are `Steps.snapshot/1` (`publish/steps.ex:205`) of the queued run. It
   makes room as in decision 3. While there is still none it snoozes
   `Placements.recheck_in(30)`. Once there is room it inserts
   `DeploymentWorker.job/5` (`workers/deployment_worker.ex:47`) for the
   same commit. It ends without acting when a deployment of the
   environment was admitted after the queued one. `:queued` is not in
   flight, so the new row admits as usual.
   Enforcement: `sandbox/FR-326` S2 and S3.

6. **Stale starts are reaped before they are counted.**
   `StrandedSandboxes.evaluate/1` (`stranded_sandboxes.ex:43`) runs every
   minute from `Workers.CheckApplications` (`check_applications.ex:40`).
   Before `count/1` (`stranded_sandboxes.ex:25`) it fails every record
   that meets all of these:
   - it reads `:starting`;
   - its `state_changed_at` is older than `ApplicationLiveness.hold_ms/0`
     (`application_liveness.ex:102`, 10 minutes);
   - its mechanism is placed (`Placements.placed?/1`, `placements.ex:75`);
   - it holds no active placement;
   - it is not in `Placements.waiting_ids/0`.
   The record moves through `mark_failed` with `:timeout` from the
   registry's closed reason set and the detail "starting since T with no
   placement and no capacity wait". A reason outside the closed set would
   need an `ash_sandbox` change.
   Enforcement: `sandbox/FR-327` S1 and S2.

7. **The capacity view carries the measured reading.** `Capacity.view/1`
   (`beam/capacity.ex:43`) builds each gateway's measure in
   `defp measure` (`capacity.ex:68`). It adds `reserved_mb` and
   `total_mb` from the gateway, plus `measured_bytes` and `measured_at`
   from the latest `GatewaySample` (`current_bytes`,
   `beam/gateway_sample.ex:72`). A gateway with no sample gives nil. It is
   exposed as today through `Lagrange.Hosting.capacity_view`
   (`sandbox.ex:247`).
   Enforcement: `sandbox/FR-328` S1 and S2.

### Reuse record

| Need | Reused | Where |
|------|--------|-------|
| Bound of the wait | `@admission_wait_ms` / `:admission_wait_ms` config | `placements.ex:57` |
| Backoff | the 500 ms to 10 s backoff of `reserve_local` | `placements.ex:591` |
| Fit check | `room_for?/1` and `reservation_mb/2` | `placements.ex:341`, `:449` |
| Waiting start | `waiting?/1`, `waiting_ids/0` (`AwaitCapacity`) | `placements.ex:411-412` |
| Recheck cadence | `recheck_in/1` | `placements.ex:384` |
| Idle selection and fresh signal | `idle_sandbox_ids/0`, `signal_fresh?/0` | `idle_sandbox_sweep_worker.ex:175`, `:86` |
| Stopping | `Lifecycle.stop_sandbox/2` with `reason: :idle` | `hosting/lifecycle.ex:44` |
| Re-admission | `DeploymentWorker.job/5`, `Steps.snapshot/1` | `deployment_worker.ex:47`, `publish/steps.ex:205` |
| Stale starts | `StrandedSandboxes`, `ApplicationLiveness.hold_ms/0` | `stranded_sandboxes.ex:25`, `application_liveness.ex:102` |
| Failure reason | registry `mark_failed` with `:timeout` | `deps/ash_sandbox/lib/ash_sandbox/registry_template.ex` |
| Measured memory | `GatewaySample.current_bytes` | `gateway_sample.ex:72` |

New: `Publish.Room`, `Workers.ResumeQueuedDeployment`, one state, two
columns and one action on `Deployment`.

## Risks / Trade-offs

- **A reaped start may be relaunched.** `:timeout` is one of
  `ColdStartWorker`'s `@host_causes` (`workers/cold_start_worker.ex:61`).
  `relaunch_neighbours/1` (`cold_start_worker.ex:222`) may then queue a
  start for a reaped record's environment. That start goes through the
  start gate and the capacity wait like any other, and decision 3 or the
  idle sweep frees it once idle. Relaunch is not changed.
- **Stopping a preview costs a cold start** on its next visit. Only the
  deploying owner's previews are stopped, only after 10 minutes with no
  request, and the row names each one.
- **A queued deploy can wait indefinitely** while the host stays full.
  That is the intent: the person's commit is kept and nothing is lost.
  The capacity item of `catch-landing-failures` and the measured column
  show the operator why.
- **The build holds a walker step for up to 15 minutes.** The step has
  one attempt and is not retried, and the Oban queue's limit bounds how
  many such steps run at once.

## Migration Plan

Two nullable columns on `hosting_deployments` (`waiting_since`,
`wait_detail`), generated by `mix ash.codegen` in each product, plus the
package's test-support migration. `:queued` is an atom in an existing
`:atom` column, so it needs no migration. Rollback: drop the columns. A
`:queued` row left behind reads as terminal to old code, because old
code treats any state outside its in-flight set as not in flight.

## Forward review

### Related changes

- `catch-landing-failures` (draft): adds the `sandbox-capacity` status
  item, the alert on over-reserved gateways (`deployment/FR-429`), and
  waiting by reservation (`sandbox/FR-320`). This change builds on that
  fit check and does not repeat it. The status item could print
  `measured_bytes` from decision 7. That would be an amendment to that
  change, not part of this one.
- `keep-the-gateway-and-product-compatible`,
  `hand-running-sandboxes-to-a-new-gateway` and
  `lagrange-hosting-owns-its-gateway` change how sandboxes reach a
  gateway. None of them touches the build's provisioning or the
  deployment states.

### Options

- Two-way door: the wait, the room maker, the reaper and the measured
  column are each removed without stored data.
- One-way door: the `:queued` state and its two columns are stored on
  deployment rows. They are cheap to keep, and dropping them means
  rewriting queued rows to `:failed`.

### Load and time budget

- Each recheck reads the gateways and their placements, two indexed
  reads, under 10 ms. Backoff reaches 10 s, so a 15-minute wait makes
  about 100 rechecks.
- The room maker issues one indexed query per recheck.
- The reaper adds one query per minute over `starting` records.

### Complexity

- Room making: O(owner's on-demand sandboxes) per recheck.
- Reaper: O(starting records) per minute.
- Capacity view: one more read per gateway.

### Resource bounds

- One build step waits at most `:admission_wait_ms`.
- One resume job per environment (unique), snoozing at the recheck
  cadence.
- Each recheck stops at most one sandbox.

### Recursion and re-entry

- A resume inserts a fresh deployment. If that deployment queues again,
  it inserts its own resume job; uniqueness per environment keeps one at
  a time.
- The room maker never stops the target it is making room for.
