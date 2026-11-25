## Why

The owner asked on 2026-11-26 for a plan where "planned changes have
their planned time, they may slip, but the plan is laid out". A forecast
(`forecast-each-change-by-capacity-and-delivery-rate`, `coding-loop/FR-934`)
moves every hour with the rate and the scope. Without a fixed plan to
compare with, nobody can see that a change is late, by how much, or why.
No requirement keeps one: approval only sets the status
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex:221`), and
the console's schedule has no planned date at all
(`apps/lagrange_console/lib/lagrange_console/schedule.ex:59`).

## What Changes

- **A baseline per change, set at approval and moved only by a person (`spec-process/FR-002`).**
  Approving a change writes `baseline:` into its `.openspec.yaml`: the
  start and end the current forecast gives it, its open task count, and
  the date. `mix gatehouse.openspec.baseline CHANGE... | --all --reason TEXT`
  rewrites baselines from the current forecast in one commit with a
  `Baseline-Reason:` trailer; it refuses an agent or runner actor. With no
  forecast file it writes nothing and says so. The baseline lives in the
  repository, so it travels with the change and its history is git's.
- **Slip is reported and explained (`coding-loop/FR-937`).** The reporter
  adds to each change's `forecast` its baseline and its slip in days
  (forecast end less baseline end), and to `forecast.repo/REPO` the
  baseline end and slip per stream and for the repository. A slip over
  `forecast: [slip_days:]` (default 7) gets one cause: `scope` when the
  change's tasks grew by more than 10 % since the baseline, `dependency`
  when a dependency's end moved later by at least the slip, else `rate`.
  A change whose slip passes the threshold opens one orchestrator item
  `slip:<change>` naming the slip and its cause; it closes when the slip
  falls under the threshold or the baseline is moved.

## Non-Goals

- Forecasting; this change only compares.
- Drawing the baseline; `draw-the-roadmap-as-a-dated-plan-with-its-ladder`
  does.
- Deadlines imposed from outside: a baseline is the plan made from the
  forecast at approval, and a person may move it with a reason.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `spec-process`: `spec-process/FR-002` (added).
- `coding-loop`: `coding-loop/FR-937` (added).

## Metric

`plan_slip_days`, lower: the median slip over approved changes with a
baseline, per repository, weekly. A first reading comes four weeks after
`--all` is run; falsified as a signal if no `slip:` item names a cause
the orchestrator acts on within those four weeks.

## Impact

- `packages/gatehouse_openspec/lib/`: approval writes `baseline:`; a
  `gatehouse.openspec.baseline` Mix task.
- `packages/lagrange_loop/lib/lagrange/loop/`: the reporter's slip fields
  and the `slip:` item.
- One person commit runs `mix gatehouse.openspec.baseline --all --reason
  "first plan"` per repository after the forecast is built, for the 561
  Lagrange and 113 RESHER changes approved before this change.
