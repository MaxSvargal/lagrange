## Evidence

Measured 2026-11-25 at 17:31 UTC on 130, the evening before the owner's
report of 2026-11-26. Script: the console's own `LagrangeConsole.Schedule`
(hotfix/console2-1125, the staging code) over the live
`state-reported.json` of `/home/dev1/loops/lagrange` and
`/home/dev1/loops/resher` (744 `openspec.change` states) and their 2,523
`loop_turn` events of the last 90 days.

| Figure | Lagrange | RESHER |
|---|---|---|
| rows, all open (no finished change is reported) | 551 | 193 |
| ratio used (no finished change, so the fallback) | 1.0 | 1.0 |
| pace, tokens per change per day | 1,500,125 | 3,364,641 |
| open rows starting exactly now | 320 | 60 |
| open rows starting before now + 24 h | 509 | 193 |
| open rows shorter than one hour | 257 | 180 |
| links drawn | 537 | 437 |
| rows on the critical path | 15 | 2 |
| last forecast end | 2026-11-27 14:31 | 2026-11-28 09:36 |
| dependency names with no row | 98 (55 distinct) | 51 (23 distinct) |

The links exist but are invisible: both ends sit at now, so each link is
a vertical stroke at one x. The 37 in-progress Lagrange changes with no
estimate all end at now.

Inputs on origin/main (Lagrange 61469e52a, RESHER 2db917e64), approved
and in-progress changes:

| Input | Lagrange | RESHER |
|---|---|---|
| changes | 561 | 113 |
| open tasks | 3,013 | 2,311 |
| open tasks with `{tokens: N}` | 1,551 (51.5 %) | 223 (9.6 %) |
| with `stream:` | 465 | 113 |
| with `priority:` | 87 | 0 |
| with `milestone:` | 0 | 7 (28 of all 194) |
| with `depends_on` | 303 | 90 |
| dependency entries (all open incl. drafts): to an open change, to an archived one, to none | 552, 98, 0 | 434, 35, 19 |

Capacity reported now: `loop.slots/379867.fornex.cloud/lagrange` = 20;
holds reported: Lagrange 45 (41 change, 2 limit, 1 stream, 1 all), RESHER
23. The schedule reads none of them.

A rough plan from the delivery rate of
`measure-each-streams-delivery-rate-from-every-landed-task`: Lagrange
landed 333 task ticks on main in 2026-11-18 to 2026-11-24, 48 a day, so
3,013 open tasks need about 63 days, to late January 2027, before new
tasks. RESHER landed 19 in the same week and 216 the week before: 2,311
open tasks take between 5 and 24 months at those rates. That spread is the
honest band the owner should see instead of "everything today".

## Context

The forecast needs the watch's order and the repository's capacity, which
live in the loop, and the delivery rate, which lives in the history. The
console reads the platform only through reported state, so the forecast
is computed in the loop and the console draws it.

## Goals / Non-Goals

Goals: a dated plan per change months ahead, capacity-limited, in start
order, dependencies first, with a late end; reasons for every change it
cannot place; the same figures on the command line.

Non-Goals: baseline and slip (their own change), the view, a per-task
size model, changing the watch.

## Decisions

- D1. List scheduling by day. Start with the in-progress changes in their
  streams' slots. Each day, in the watch's order
  (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:633`), start every
  change whose dependencies have ended and whose stream has a free slot.
  The slots of all streams never exceed the repository's turn limit.
- D2. Duration. A started change's speed is its stream's median weekly
  rate divided by the stream's slots, in tasks per day; it lasts its open
  tasks at that speed. The late end repeats the run with the
  20th-percentile rate. A `thin` stream uses the repository's rate per
  slot. Both ends keep the dependency order, so the late plan is a
  plan too, not a margin.
- D3. Rung. The dependency rung is the wave of
  `packages/gatehouse_openspec/lib/gatehouse/open_spec/roadmap.ex:151`
  (wave 0: every dependency met). The view groups by it.
- D4. Critical chain. Walk back from the change that ends last, through
  the dependency that ends last, or through the change that held its slot
  when it waited for one; mark each step.
- D5. Unplaced reasons, in this order: `draft`, `cycle`,
  `unknown_dependency` (with the name), `no_tasks`, `no_rate`. A change
  whose dependency is unplaced is unplaced with `after_unplaced`.
- D6. Holds. A change, stream or limit hold leaves the change placed and
  marks it `held` with the hold's target. An `all` hold marks the
  forecast `held` with its since time, since a plan is what the owner
  needs when the loop is stopped.
- D7. Where and how often. The reporter calls the forecast when the base
  commit changed or the last forecast is older than one hour (one
  computation of about 600 changes and 6,000 tasks), keeps it in
  `.git/gatehouse/forecast.json`, and reports from that file every
  minute. A failure keeps the last file and reports its age.
- D8. Configuration. `forecast: [wip: %{"gates" => 3}, window_days: 28]`
  in the product's loop settings; unset streams use the measured
  concurrency.

## Risks

- Task counts treat a small and a large task alike; the band carries
  that, and `coding-loop/FR-660` can weight tasks once it is built.
- New tasks are added after planning. The forecast moves later as they
  land in `tasks.md`; the baseline change shows that as slip with the
  cause `scope`.
- RESHER names 19 dependencies by number only (for example `151`); they
  are `unknown_dependency` until RESHER writes the full names. The report
  that goes with this draft asks RESHER to fix them.
