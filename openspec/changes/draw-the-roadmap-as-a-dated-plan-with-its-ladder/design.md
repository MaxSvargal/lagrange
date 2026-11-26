## Evidence

Measured 2026-11-25 at 17:31 UTC on 130 for the owner's report of
2026-11-26, with the console's own `LagrangeConsole.Schedule` from
hotfix/console2-1125 (the staging code) over the live reported state of
both loops (744 changes) and 2,523 loop turn events. First rows the page
orders by start:

- Lagrange: the 37 in-progress changes come first, each from its status
  date (2026-11-01 to 2026-11-05 for the first 20) to now, all with an
  estimate of 0 and 0 tokens spent in 90 days, so every one ends exactly
  now; then 320 approved changes starting exactly now. Last end of the
  repository: 2026-11-27 14:31.
- RESHER: the first 20 rows all start and end at now (0.0 hours), among
  them `08-add-notifications-and-integration-framework` (0 of 42 tasks,
  58 million tokens spent), `13-create-employees-and-protect-personal-data`
  (0 of 48) and `14-define-price-types-and-prices` (0 of 40). Last end:
  2026-11-28 09:36.
- The critical path marks 15 Lagrange rows and 2 RESHER rows; 537 and 437
  links are drawn, from now to now.
- `mix gatehouse.openspec.roadmap --json` on origin/main 61469e52a: 584
  changes in waves 0 to 13 (386, 65, 33, 16, 10, 12, 11, 6, 8, 9, 9, 12, 5,
  2). The ladder exists in the platform and the page does not show it.
- RESHER `docs/roadmap.md` names milestones M0 to M18 and the changes
  closing each; 28 RESHER changes carry `milestone:`.

The prototype (`~/orch/console-proto-1126/js/pages/changes.js`, the
owner's reference): the same placement rule as FR-003 (line 20: an
unstarted change starts at the later of now and its dependencies' ends),
a fixed pace per repository (line 3), and 25 sample changes, 8 of them
finished in the past, each with an estimate. Its layout is what the owner
wants: rows grouped by repository, elbow links, a now line, bar text with
tasks and cost, a critical colour. This change keeps that layout and adds
what the prototype lacked: capacity, a band, the baseline, rungs, finish
marks and the unplaced list.

## Context

The console renders only; the loop computes. The page stays readable at
600 changes by grouping by stream and collapsing a lane to its finish
marks.

## Goals / Non-Goals

Goals: a plan the owner reads months ahead, per stream and product, with
order, ladder, baseline and slip; honest gaps.

Non-Goals: any date arithmetic in the console; the queue view.

## Decisions

- D1. Sketch of the schedule view (one repository):

  ```
  LAGRANGE  forecast 2026-11-26 09:00 · rates of 28 days · finish 2027-01-27 (late 2027-03-10)
              Dec 2026        Jan 2027        Feb 2027        Mar 2027
  gates (3 slots) ................................................ ◆ 2027-01-20 / 02-18
   R0 #1 admit-coders...   ███████──┤                     +4 d
   R1 #4 queue-heavy...           └─▶████████──────┤
  loop (2 slots)
   R0 #2 commit-a-steer... ████─┤ ▔▔▔ baseline
   ...
  Unplaced: no_tasks 3 · unknown_dependency 0 · draft 22
  ```

  Bars are the forecast; `──┤` is the late end; the thin bar under a row
  is its baseline; `+4 d` is the slip.
- D2. A lane collapses to one summary row (first start, finish, late
  finish, count) by default when it has more than 20 rows; expanding it
  shows its rows.
- D3. Ladder view: one column per rung, changes as cards in rank order,
  each card with its forecast end; links between cards on hover.
- D4. `schedule.ex` keeps the counts, waiting and ready marks and the
  estimate-against-actual figures; placement comes from the reported
  forecast.
- D5. Labels and dates follow `monitoring-console/FR-030`.

## Risks

- Until the forecast change is built, the page reads `forecast not
  reported` for every repository instead of drawing a misleading plan;
  that is intended.
