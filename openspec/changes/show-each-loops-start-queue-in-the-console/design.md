## Evidence

Measured 2026-11-25 on the dev1 loops (lane loopqueue-1125, read only;
`mix lagrange.loop status` and `roadmap` as dev1, both exit 0, and the
loops' `state-reported.json`):

- The owner's question: "the console shows nothing planned for the loop,
  why?" The Overview loop cards listed no run and the Changes page showed
  only the console's own forecast. No page showed a start queue.
- Both loops were held at once: `all` set by person ("stop and
  redistribute load; restart on new code after train35, ciroute and host
  converge"), plus 38 Lagrange and 17 RESHER orchestrator pauses of single
  changes, plus the stream holds `stream:loop` (Lagrange, parks 0.6 over
  0.3) and `stream:core` (RESHER, 0.9). Holds are listed on the Waiting
  page (`apps/lagrange_console/lib/lagrange_console/waits.ex:8`), apart from
  the changes they hold.
- RESHER showed `Rev: limits 0, priority 0`: no change carried a
  `priority:` line, so the unprioritized hold held all 112 candidates.
- Lagrange read its priorities from a local base that had diverged
  (4 commits the mirror lacked, 314 the local branch lacked), so its order
  differed from main's: `drive-a-loop-from-a-chat-within-limits` was
  priority 1 on the loop's base and 15 on main. Nobody could see that from
  the console.
- The reporter's file `state-reported.json` of the Lagrange loop held 551
  `openspec.change` subjects and no priority field, for example
  `drive-a-loop-from-a-chat-within-limits` = `{approved, 2/11, ...}`
  (`packages/lagrange_loop/lib/lagrange/loop/state_reporter.ex:117-142`).
- The console's own forecast ignores the loop's order: it marks every open
  change with no open dependency `ready`
  (`apps/lagrange_console/lib/lagrange_console/schedule.ex:95`) and starts
  every change at `now` or after its dependencies
  (`apps/lagrange_console/lib/lagrange_console/schedule.ex:169`).
- The loop card lists only running runs
  (`apps/lagrange_console/lib/lagrange_console/work.ex:117-118`).
- The watch has the answer already: `decide/2` returns the start lines and
  a reason per waiting change
  (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:385-386`), ordered by
  `order/1` (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:633`); the
  unprioritized hold is `Lagrange.Loop.PriorityHold`
  (`packages/lagrange_loop/lib/lagrange/loop/priority_hold.ex:4`).

## Context

Two things decide what a loop starts: the loop's own order and its holds.
Only the watch holds both. A console that computes an order from the
`openspec.change` rows would repeat the error of `schedule.ex`: it would
ignore priority and holds, and it would drift whenever the watch's rules
change. So the loop reports its decision and the console shows it.

## Goals / Non-Goals

Goals: per loop, the changes in the order the watch would start them, each
with one state and the named reason; a named cause when nothing can start;
no ordering in the console.

Non-goals: changing the watch's order or holds, replacing the forecast of
`monitoring-console/FR-003`, acting on a hold from the console.

## Decisions

- **D1. The reporter reuses the watch's decision.** The reporter calls the
  same ranking and the same hold and claim lookups the watch uses
  (`decide/2` with the tick's context, or a function it exposes for this),
  so the queue and the next start cannot disagree. Rejected: recomputing
  the order in the reporter, which is a second copy of the rules.
- **D2. One subject per loop.** `loop.queue/REPO` carries the whole queue
  as a list, beside `loop.hold/ID`; the console reads one row, not 500.
  The list is capped at the first 50 entries with a `total` count, so a
  RESHER queue of 112 does not grow the wire.
- **D3. One state per entry; the first reason wins.** An entry that is
  both claimed and held reads by the reason the watch gives first, and the
  detail names the others.
- **D4. The cause of an empty queue is chosen by a fixed order** (the `all`
  hold first), so the page names the one thing to lift first.
- **D5. Missing is not empty.** A loop with no `loop.queue` subject (an old
  reporter) shows `queue not reported`.

## Risks

- A queue computed on a stale base reads fine and is wrong, as the
  Lagrange loop's was on 2026-11-25. The subject carries the base commit
  it was computed on, and the card prints it, so a diverged base shows.
- Wire size: bounded by D2.
