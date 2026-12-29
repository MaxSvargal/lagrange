## Why

On 2026-11-26 the owner wrote, about Changes -> Roadmap on staging: "Why
does every change start today? Where are the size and the time frames?
Why is there no explicit ladder of dependencies and order? Only a couple
show something, unclearly." The page draws what
`monitoring-console/FR-003` asks
(`openspec/changes/archive/2026-12-29-watch-the-platform-from-a-console-app/specs/monitoring-console/spec.md:62`):
a change not started begins at the latest end of its dependencies, and
the console computes that itself
(`apps/lagrange_console/lib/lagrange_console/schedule.ex:169`). A row with
no end is drawn from its start to its start
(`apps/lagrange_console/lib/lagrange_console_web/live/changes_live.ex:66`).
With the live data, 509 of 551 Lagrange changes and all 193 RESHER
changes start within a day, 437 open rows are under an hour long, and the
dependency links run from now to now, so they are invisible.

The prototype the owner points to (`console-proto-1126`, `js/pages/changes.js`)
uses the same rule. It looks right only because its 25 sample changes
have finished history, estimates in the unit of its fixed pace and short
dependency chains; with 386 changes in dependency wave 0 (origin/main
roadmap, 2026-11-25) it would stack them at now too.

## What Changes

- **The Roadmap draws the reported forecast as a dated plan (`monitoring-console/FR-036`).**
  The console reads the `forecast` of each `openspec.change` and the
  `forecast.repo/REPO` subject of `forecast-each-change-by-capacity-and-delivery-rate`
  (`coding-loop/FR-936`) and computes no date. Per repository, one
  swimlane per stream; in a lane, rows by rung, then rank. A bar runs from
  start to end with a thin whisker to the late end. The baseline of
  `keep-a-baseline-plan-and-show-each-slip` (`coding-loop/FR-937`) is a thin
  bar under it, with the slip in days beside the bar, marked when it
  passes the threshold. An in-progress change is filled up to now. The
  time axis runs from 14 days back to the latest late end, in weeks and
  months. The header names when the forecast was computed, the rate
  window and each stream's slots.
- **The dependency ladder, order and finish dates are explicit (`monitoring-console/FR-037`).**
  Each row shows its rung (`R0`, `R1`, ...) and rank, and its dependencies
  as elbow links from the end of one bar to the start of the next; the
  critical chain is drawn in the critical colour. Each stream lane ends
  in a finish mark at its end and late end, each repository in a finish
  line, and each `milestone:` in a diamond at its end. A ladder view
  lists the rungs as columns with their changes in rank order.
- **Missing data is said, not drawn at today (`monitoring-console/FR-038`).**
  Unplaced changes are listed below the chart, grouped by reason, with
  counts and names; no bar is drawn for them. A repository with no
  reported forecast reads `forecast not reported` and draws no bar. A held
  change or forecast is marked with its hold.
- **An SCR to the console change.** `watch-the-platform-from-a-console-app`
  gets `scr/005-roadmap-from-the-reported-forecast.md`, proposing that the
  schedule paragraph of `monitoring-console/FR-003` point to these three
  requirements.

## Non-Goals

- Computing the forecast, the baseline or the slip in the console.
- The live start queue; the draft `show-each-loops-start-queue-in-the-console`
  (on lane/nextview-1125) lists it.
- The flow view and the estimate-against-actual chart of FR-003 stay.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `monitoring-console`: `monitoring-console/FR-036`, `FR-037` and `FR-038`
  (added).

## Metric

`roadmap_rows_at_now`, lower: the share of open changes whose drawn start
is within one day of now while the loop is held. It is 92 % for Lagrange
and 100 % for RESHER on 2026-11-25; it should equal the share the forecast
starts in that day. Falsified if the owner still cannot read a finish date
per stream from the page.

## Impact

- `apps/lagrange_console/lib/lagrange_console/schedule.ex`: reads the
  forecast instead of placing rows.
- `apps/lagrange_console/lib/lagrange_console_web/live/changes_live.ex` and
  the chart hook: lanes, whiskers, baselines, rungs, finish marks, the
  ladder and the unplaced list, in both language catalogues.
- `openspec/changes/archive/2026-12-29-watch-the-platform-from-a-console-app/scr/`: one SCR.
