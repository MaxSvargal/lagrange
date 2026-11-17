## Context

See proposal.md, Why. A heavy run takes its product's seat, then, when
`GATEHOUSE_HOST_HEAVY_RUNS` is set, one of that many host seats, loopback
ports from 47000 down whose records live in `/tmp` for every account
(`Gatehouse.HeavyRun.Records`, `testing/FR-1231`). Queued runs of one
product are tickets in its queue directory, admitted first come, first
served, each with its admission and end times and exit code
(`Gatehouse.HeavyRun.Queue`, `testing/FR-1239`). On dev1
`PREPUSH_SEATS=2`, `PREPUSH_HOST_HEAVY_RUNS=2` and `LANE_GATE_SEATS=2`.

## Evidence

MEASURED 2026-11-16 on dev1: a RESHER prepush that ran 113 s waited about
40 minutes before its first step, while Lagrange prepush runs of 100
minutes and more held the host seats (b0216ad8 ran 111 minutes).
Assumption, checked by task 1.1: the wait was for a host seat, not for a
RESHER seat or the RESHER queue. The measurement names a seat wait;
task 1.1 reads the run's wait lines to confirm which seat.

MEASURED 2026-11-17 on dev1 (task 1.1), from `~/loops/logs/prepush-beb2fd49.*`
and the `resher-2` clone's events: the run is RESHER prepush `beb2fd49`
(branch `land/1116s`, seat 2). It took its product seat at once (`wait`
event `on: heavy_run`, 1 ms, 14:41:09Z) and then waited for a host seat:
41 waiting lines, each naming two holders, the two host seats of
`PREPUSH_HOST_HEAVY_RUNS=2` (its product seats are 3,
`PREPUSH_HEAVY_RUNS=3`): `mix prepush (pid 217212, in
/home/dev1/loops/_loop/worktrees/lagrange/1d73a37c, since
2026-11-16T12:45:49Z)` and `mix prepush (pid 566264, in
/home/dev1/prepush/lagrange, since 2026-11-16T13:36:11Z)`. Its gate ran
140.7 s (`gate_run` 15:24:02Z), so the host-seat wait was about 40.5
minutes. The seat is a host seat, so `testing/FR-1315` aims at the seat
it waited for.

Also read: the run's prepush step failed at 113.2 s on a text check, so
the run was short because it was red early, not because RESHER's proof
is short. RESHER's other prepush runs of 2026-11-16 in the `resher` clone
took 542, 4,816, 3,428, 3,755, 3,599 and 2,358 s; the `resher-2` clone
had no prepush before this one. On dev1 `PREPUSH_QUEUE` is empty, so no
prepush has a queue ticket (`queue-47047` is empty) and RESHER and
Lagrange share one account's queue directory and product seats. Under
`testing/FR-1314` as written this run would have had no prediction, and
with a history it would have been predicted near 3,600 s; either way it
would have waited (SCR-001).

## Goals / Non-Goals

**Goals:** a short run never waits a long run's wall time; long runs keep
every seat they have today.

**Non-Goals:** shortest-job-first among long runs; killing or pausing a
run; a new memory bound.

## Decisions

- **D1. Extra seats, not reserved ones.** Short seats are added beside
  the host seats, from a separate port range, so long runs keep both host
  seats. *Alternative:* reserve one of the two host seats for short runs.
  Rejected: it halves the long runs' seats, and long runs are the ones
  that land Lagrange.
- **D2. Predict from tickets.** The prediction reads the product's queue
  tickets on this host (admission to end, exit 0 or 1, same command), the
  last 5, median; the tickets are kept 7 days already. *Alternative:* a
  size the caller declares (`--short`). Rejected: a caller would
  declare it to skip the line, and the record already knows.
- **D3. A short seat is a host seat in every other way.** It is a held
  port the kernel frees with the process and has a record for waiters, so
  `testing/FR-1231/S3`'s dead-holder case holds for it unchanged.
- **D4. Overrun is reported, not punished.** A run on a short seat that
  passes 3 times the threshold is named in its log; its ticket's time
  enters the next prediction, so a product that grows stops being short.
- **D5. Memory.** Each run stays inside its account's `prepush.slice`
  (`MemoryHigh` 14G, `MemoryMax` 18G), and a short run's 113 s at the
  measured local peak of 1.8 GiB (`size-local-gate-slots-by-measured-peak`
  design, Evidence) is far below either. The role default is 1 short
  seat.
- **D6. Enforcement.** `testing/FR-1315/S1` to `S5` run in
  `host_heavy_seat_test.exs` with fixture tickets and held ports for the
  long runs; `testing/FR-1314` runs over fixture ticket files.

## Reuse record

- `Gatehouse.HeavyRun.Records.host_seats/0` and its records: adopted; the
  short seats are a second list beside it.
- `Gatehouse.HeavyRun.Queue` tickets: adopted as the history.
- `admit-gate-waiters-in-arrival-order` (`testing/FR-1277`): not adopted;
  it orders gate slot waiters on one machine and keeps arrival order.
- `give-the-main-proof-priority` (`testing/FR-294`): complementary; it
  ranks main's run first, which is a long Lagrange run, not a short one.
- `schedule-gate-work-by-measured-cost` (`testing/FR-1219`): not adopted;
  it orders steps inside one gate.

## Risks / Trade-offs

- [Three heavy runs at once slow the two long ones] The short run lasts
  minutes and the slices' CPU weights share the machine; the long runs'
  step times show the cost in their summaries.
- [A product's prediction is stale after a big change] The overrun line
  names it, and the next 5 runs move the median.
- [Two short runs arrive together] With 1 short seat the second waits for
  it or a host seat, whichever frees first, which is still minutes.

## Migration Plan

Deploy the package, then set the role variables on dev1; with them unset
the host behaves as today.
