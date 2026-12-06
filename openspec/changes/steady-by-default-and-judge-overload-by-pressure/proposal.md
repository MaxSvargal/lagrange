## Why

The owner, 2026-12-07 (translated): "Yes, take them all. Some already have specs; update them and take them into work."
This answers the orchestrator's proposals to bring a precommit on loop host 217 to 5 to 10 minutes by performance work.
A step that declares nothing and runs no `Gatehouse.Check` is load-sensitive (`Gatehouse.Step.load/1`), so a static
step's red waits up to 10 minutes for a seat under the load ceiling before it is reported, and on 217 the one-minute
load sits above the ceiling all day (`## Evidence`). Both halves are wrong for 217: most steps cannot fail from load,
and load average counts threads that wait, not how much a gate was starved.

## Evidence

- `packages/gatehouse/lib/gatehouse/step.ex:106`: undeclared, no check, gives `:sensitive`.
- 64b99241c0 marked seven static steps `load: :steady` by hand after 32 overload waits in the last 200 precommits on
  217, none of which ended in a rerun; 16 `load: :steady` declarations now stand in `ops/lib/gates.ex` and
  `packages/gatehouse/lib/gatehouse/steps.ex`, none `:sensitive`.
- 217, read 2026-12-07: 16 cores, ceiling 24 (`Gatehouse.HeavyRun.Seat.ceiling/1`, 1.5 per core), one-minute load 29
  to 40, `/proc/pressure/cpu` some avg10 47.9 and avg60 47.3; precommit logs show red sensitive steps waiting up to
  600 seconds (`@wait_ms` in `packages/gatehouse/lib/gatehouse/gates/overload.ex`).

## Open changes matched

- `rerun-only-load-sensitive-steps-on-overload` (approved, `testing/FR-1378`): defines steady and sensitive with
  sensitive as the default. Not edited; this change adds `testing/FR-2055` that turns the default, and
  `FR-1378/S2`'s fixture (`affected` declaring nothing) then needs `load: :sensitive` (open question).
- `rerun-an-overload-red-only-where-load-can-change-it` (approved, `testing/FR-1422`): what a suites rerun reruns.
  Unchanged; cited.
- `count-a-hosts-effective-cores-in-its-load-rules` (approved, `testing/FR-538`, `FR-539`): the core count behind the
  ceiling. Kept as the fallback where pressure cannot be read.
- `admit-a-gate-run-by-cpu-pressure-and-free-memory` (approved and built, `deployment/FR-1586`): the lane gate admits
  a run by `/proc/pressure/cpu`. This change reads the same file, and the gate's own cgroup, for overload.
- `derive-a-hosts-gate-settings-from-its-facts` (draft): derives host gate settings; the pressure bound is one more.
  Not extended (a different unit); cited.

## What Changes

- **`testing/FR-2055`: a step is steady unless it declares `load: :sensitive`.** Steps that run tests, boot a
  product or wait on a clock declare it; the redundant `load: :steady` declarations go; `gates.check` finds a step
  that runs tests and declares nothing.
- **`testing/FR-2056`: overload is judged by CPU pressure where Linux reports it.** A sensitive step's red is an
  overload red when the gate's own cgroup was stalled for at least `GATEHOUSE_CPU_PRESSURE` percent of the step's
  time; a seat takes a rerun when its pressure is under that bound. Load against the ceiling stays the fallback on
  hosts without pressure files (macOS).

## Non-Goals

- Changing what a rerun reruns (`testing/FR-1422`) or the one shared wait (`testing/FR-1379`).
- Pressure on macOS: it has none; the load ceiling stays there.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-2055` and `testing/FR-2056`.

## Metric

- `precommit_overload_wait_seconds_on_217`: seconds per precommit on 217 spent waiting for a seat for an overload
  rerun, from `step_overload` events. Before: up to 600 per red step. Target: 0 for steps that run no tests.

## Impact

- `packages/gatehouse`: `Gatehouse.Step.load/1`, `Gatehouse.Gates.Overload`, `Gatehouse.HeavyRun.Seat`, the step
  lists in `Gatehouse.Steps`; `ops/lib/gates.ex` (Lagrange's own steps).
- `packages/lagrange_host`: the loop host role sets `GATEHOUSE_CPU_PRESSURE` from the same value as
  `LANE_GATE_CPU_PRESSURE`.

## Consumers

- Every product's gate steps through `packages/gatehouse/lib/gatehouse/step.ex`: a step a product declared with no
  `load:` and no check becomes steady, so its red under load fails at once instead of rerunning.
  - Cost: a product step that runs tests must declare `load: :sensitive`; `gates.check` names it.
  - Escape hatch: `load: :sensitive` on the step.
- The loop host role in `packages/lagrange_host` and the readers of `gate_step` events (the weekly report): one more
  setting and two more event fields, `stall` and `stall_source`.
