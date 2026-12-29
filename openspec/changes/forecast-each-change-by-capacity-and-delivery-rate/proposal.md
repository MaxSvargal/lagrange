## Why

The owner opened Changes -> Roadmap on 2026-11-26 and asked why every
change starts today, where the sizes and time frames are, and why nothing
is placed in time from measured expectations. The console builds its
schedule itself (`apps/lagrange_console/lib/lagrange_console/schedule.ex:138`),
and a change not started starts at the later of now and its dependencies'
ends (`apps/lagrange_console/lib/lagrange_console/schedule.ex:169`), as
`monitoring-console/FR-003` asks
(`openspec/changes/archive/2026-12-29-watch-the-platform-from-a-console-app/specs/monitoring-console/spec.md:62`).
Nothing limits how many changes run at once, so every approved change with
no open dependency starts now. Run over the live reported state of both
loops with the console's own `Schedule.build`, 509 of 551 Lagrange changes
and all 193 RESHER changes start before now plus 24 hours, and the last
forecast end of 3,013 open Lagrange tasks is two days away.

The loop already knows most of what a real plan needs, and none of it
reaches the console:

- the start order, priority then the changes waiting then id
  (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:633`);
- the dependency waves (`packages/gatehouse_openspec/lib/gatehouse/open_spec/roadmap.ex:151`);
- the machine's turn limit (`packages/lagrange_loop/lib/lagrange/loop/limits.ex:41`);
- each change's tasks, stream and holds.

The state reporter sends only status, level, dependencies, tick counts, a
token estimate and tokens spent per change
(`packages/lagrange_loop/lib/lagrange/loop/state_reporter.ex:131`).

## What Changes

- **A forecast per change from capacity and delivery rate (`coding-loop/FR-934`).**
  `Lagrange.Loop.Forecast` places the approved and in-progress changes of
  a repository on a calendar. It takes them in the watch's start order,
  never before every dependency's end. Each stream runs at most its work
  in progress at once: the configured `forecast: [wip:]`, else the
  measured median of `verification/FR-1419`, never more than the
  repository's turn limit. A change lasts its open tasks divided by its
  share of the stream's median weekly rate, and its late end uses the
  20th-percentile rate. The result per change is the start, the end, the
  late end, the dependency rung (wave) and the rank. Per stream, per
  repository and per `milestone:` it is the end and the late end, plus the
  critical chain that sets the repository's end.
- **Missing data is named, never drawn at now (`coding-loop/FR-935`).**
  A change with no tasks, a stream and repository with no landed task in
  the window, a dependency that names no change, or a dependency cycle
  leave the change unplaced, with the reason. A held change is placed and
  marked with its hold; a loop-wide hold marks the whole forecast.
- **The reporter sends the forecast (`coding-loop/FR-936`).** Each
  `openspec.change` value carries `priority`, `stream`, `milestone` and a
  `forecast` map. A `forecast.repo/REPO` subject carries the time it was
  computed, the base commit, the window, the per-stream rate, work in
  progress and ends, the repository's end, the milestones, the critical
  chain and the unplaced counts. The forecast is recomputed when the base
  commit changes or an hour has passed, and written to
  `.git/gatehouse/forecast.json`. `mix lagrange.loop forecast [--json]`
  prints it and changes nothing.

## Non-Goals

- The baseline and the slip; `keep-a-baseline-plan-and-show-each-slip`
  keeps them.
- Drawing; `draw-the-roadmap-as-a-dated-plan-with-its-ladder` renders this
  forecast.
- The live start queue of the watch; the draft
  `show-each-loops-start-queue-in-the-console` (on
  lane/nextview-1125) reports it, and this forecast reads the same order.
- Changing how the watch starts changes.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-934`, `FR-935` and `FR-936` (added).

## Metric

`forecast_end_error`, lower: for each change archived in a week, the
absolute days between its archive date and the end the forecast gave four
weeks earlier, median over the week. Falsified if after eight weeks it is
not below half the error of the FR-003 schedule (which ends every open
Lagrange change within two days).

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/`: a forecast module, the
  reporter fields and subject, the `forecast` verb.
- `measure-each-streams-delivery-rate-from-every-landed-task`
  (`verification/FR-1419`) gives the rate; this change depends on it.
- Related, not a dependency: the approved
  `estimate-a-task-from-similar-finished-tasks` (`coding-loop/FR-660`)
  can later weight tasks by predicted size.
