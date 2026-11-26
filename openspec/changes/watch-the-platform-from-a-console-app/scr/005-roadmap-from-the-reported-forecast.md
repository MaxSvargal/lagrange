# SCR-005: the schedule of FR-003 starts every unstarted change at now

Status: accepted

Recommended: accept option (a); the Roadmap draws the forecast the loop
reports (`monitoring-console/FR-036` to `FR-038` of the draft
`draw-the-roadmap-as-a-dated-plan-with-its-ladder`).

## Trigger

Signature: spec gap
Criterion: `monitoring-console/FR-003`
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

`monitoring-console/FR-003`: "A change not started starts at the latest
forecast end of its dependencies and lasts its estimate times the ratio
at the same pace."

## Why the loop cannot satisfy it

The text is met and the result is not a plan. Nothing bounds how many
changes run at once, so every change with no open dependency starts now:
on 2026-11-25, 509 of 551 Lagrange changes and all 193 RESHER changes
started within a day on the staging code. The estimate is the context a
task adds to a session (`coder-sessions` FR-052) while the pace counts
every token of every turn, so durations shrink to hours; and no finished
change is reported, so the ratio is always 1.0. The owner asked on
2026-11-26 for planned dates months ahead, a dependency ladder, finish
dates and slips.

## Fault layer

Spec

## Proposed replacement

(a) Replace the schedule paragraph of FR-003 from "It SHALL draw the
changes as a schedule" to "marked as its critical path" with: "It SHALL
draw the changes as the dated plan of `monitoring-console/FR-036`, with
the ladder and finish dates of `monitoring-console/FR-037` and the
unplaced list of `monitoring-console/FR-038`." Scenarios S1, S3 and S4
move to those requirements; S2 stays.

(b) Keep FR-003 and add a capacity limit and a unit fix to the console's
own placement. Rejected in the recommendation: the console would repeat
the loop's order and limits and drift from them.

## Behavior change?

**YES**

The Roadmap stops placing changes and draws the reported forecast.

## Blast radius

contained
Capabilities affected: monitoring-console

## Downstream regeneration required

- [ ] specs/monitoring-console/spec.md, `FR-003`
- [ ] `apps/lagrange_console/lib/lagrange_console/schedule.ex` takes placement from the reported forecast
- [ ] `apps/lagrange_console/lib/lagrange_console_web/live/changes_live.ex` draws it

## Alternatives considered

- Compute the forecast in the console: rejected, the console reads the
  platform only through the observability domain and has no access to the
  watch's order, holds or turn limit.

## Decision

Accepted, option (a).

By: orchestrator for the owner
Date: 2026-11-25
Rationale: the owner's standing order of 2026-11-25, "Prinimay rekomendovannoe" (accept the recommended), and this SCR recommends option (a); the schedule paragraph of FR-003 is replaced by the reported forecast of FR-036 to FR-038.
