## Evidence

Measured 2026-11-25 between 17:30 and 18:00 UTC on 130, the evening before
the owner's report of 2026-11-26 on Changes -> Roadmap ("why does every
change start today"). Sources: Lagrange origin/main 61469e52a, RESHER
origin/main 2db917e64, and the loop checkouts' events files
(`/home/dev1/loops/{lagrange,resher}/.git/gatehouse/events.jsonl`).

- Loop turns. Lagrange: 2,001 `loop_turn` events from 2026-11-08 to
  2026-11-25, over 1,047 distinct change and task pairs (1,995 on opus).
  RESHER: 128 events, 56 pairs, the last on 2026-11-17.
- Coverage. Of 1,090 task ticks on Lagrange main since 2026-11-08 (one per
  `Task:` trailer value), 134 have a loop turn for the same pair: 12.3 %.
  Lanes and trains landed the rest, and nothing counts them per change.
- Units. Per closed pair, the median of input + cache writes + cache reads
  + output is 1,616,594 tokens (90th percentile 6,641,296); without cache
  reads it is 71,563. The `{tokens: N}` markers of open tasks are 10,000
  to 80,000. Median wall per pair: 23 min (90th percentile 135 min); RESHER
  14 min and 121 min.
- Landed ticks per stream, Lagrange main 2026-11-11 to 2026-11-24, against
  open tasks of approved and in-progress changes: gates 319 / 1,045,
  runtime 95 / 382, coding-loop 75 / 430, loop 55 / 384, testing 59 / 74,
  accounts 14 / 41, loop-host 6 / 37, verification 3 / 41, no stream 61 /
  570, and 352 ticks of changes archived since. Per day over the last
  seven days (2026-11-18 to 2026-11-24): 28, 112, 53, 62, 22, 21, 35.
- RESHER main: 235 task commits since 2026-10-28; 216 of the 235 in
  2026-11-11 to 2026-11-17, 19 in 2026-11-18 to 2026-11-24. Its streams
  V, S, H, O, P, R landed nothing in 14 days; core landed 131.

## Context

The rate must count what reaches the base, from any source, because that
is what ends a change. History is the one record every path writes:
`gatehouse.openspec.task_commit` writes the trailers for lanes and the
runner writes them for the loop.

## Goals / Non-Goals

Goals: one rate per repository and stream with a spread, counted from the
base; the estimate and size of each closed loop task in its outcome record.

Non-Goals: dates (the forecast change), a per-task predictor
(`coding-loop/FR-660`), cost figures (the weekly report keeps them).

## Decisions

- D1. Unit of work is the landed task. A task tick is counted once per
  `Change:`/`Task:` pair on the first-parent history; a revert removes its
  pair. Tokens stay a cost figure; the rate is tasks per week. Tasks
  differ in size, but over 28 days per stream the count is the figure the
  history holds for every source; token sizes exist for 51.5 % of open
  Lagrange tasks and 9.6 % of RESHER's.
- D2. Spread from weekly rates. The median and the 20th percentile of the
  weekly counts of the window give the expected and the late rate. Four
  weeks give a coarse percentile; it is labelled with the window so the
  reader sees how many weeks back it.
- D3. Stream of an archived change is read from its archived
  `.openspec.yaml`; a pair whose change has no `stream:` counts under
  `none`, which the forecast treats as its own stream.
- D4. Concurrency. The median number of distinct changes with a landed
  tick per day is the measured work in progress per stream; the forecast
  uses it when no limit is configured.
- D5. The `closed` envelope adds `estimate`, `size`, `stream` and `level`
  from the data the runner already holds; nothing new is measured.

## Risks

- A squash or a hand commit without trailers is not counted. The rate
  prints the count of first-parent commits that change a `tasks.md` tick
  without a trailer, so the gap is visible.
- Bursty weeks (train landings) widen the spread; that is the honest band.
