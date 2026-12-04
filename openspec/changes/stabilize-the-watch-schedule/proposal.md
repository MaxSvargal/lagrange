## Why

The owner asked on 2026-12-04 to fix every problem and stabilize the
loops. Read on 130 from the loop database `lagrange_loop_dev1`, the watch
journal and the inbox, exported 2026-12-04 05:15Z: in 7 days the Lagrange
loop converged 10 loops and failed 234, the RESHER loop 9 and 164. The
watch's schedule (what starts, what waits, what never comes back) causes
most of the waiting. The start rule is
`packages/lagrange_loop/lib/lagrange/loop/watch.ex:518`, the slot fit
`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1212`, the restart of
a crashed change `packages/lagrange_loop/lib/lagrange/loop/watch.ex:1380`
and the crash class `packages/lagrange_loop/lib/lagrange/loop/crashes.ex:50`:

| Item | Measured | Cause |
|---|---|---|
| a | 132 `start_refused` in 7 days, about 20 an hour on 12-04; one line of four changes refused on each of 46 ticks | the start rule picks `hand-each-coder-task-its-context-pack`, which parked loop 75fb1208 keeps; `LoopMove.start` refuses the whole line |
| b | 152 changes per tick wait on "no free slot of .../lagrange-8671cc63: 0 held by parked loops (), 1 by running loops" with 12 slots and 1 owner file | `decide/2` counts each admitted change as a slot; a line of 4 counts 4, and the refused line and 6 lines lost to claims fill the other 7 |
| c | 98 changes per tick wait on "its loop X ended failed ...; the watch does not start it again until mix lagrange.loop resume"; 13 of 41 `crashed` events are `platform`, and 24 of the 27 `change` ones are the loop database's `Postgrex 57014 query_canceled` | a platform crash after an earlier failure of the change never meets `coding-loop/FR-325`'s "every loop resumable"; a loop-database error is read as the change's |
| d | 36 changes per tick wait on the path lock of `docs/agents/measurements.md`, 9 on `ops/lib/gates.ex`, others on `packages/gatehouse` | an append-only shared page and a package-wide path take an exclusive lock |
| e | 3 changes wait every tick on a claim "kept when loop c83ba170 was stopped" (also 27f972a3, 383c8c09), 47 ticks each | a claim kept at a stop has no rule that ends it, while `coding-loop/FR-397` counts the stop as resumable |
| f | 30000 journal lines in 2 h 16 min, about 650 per tick | each tick prints every waiting change |

## Evidence

- `packages/lagrange_loop/lib/lagrange/loop/watch.ex`: `decide/2` checked `slot_full(ctx[:slots], length(starts))` per admitted change; `ran/3` required every loop of a change resumable before `Crashes.decide/4`; `summary/1` printed every wait.
- `packages/lagrange_loop/lib/lagrange/loop/crashes.ex`: `class/3` read only a full disk as the host's.
- `docs/agents/measurements.md`, "From the watch's schedule": the figures above, with their commands.

## What Changes

- **A parked loop's change is no start candidate** (`coding-loop/FR-2012`):
  the change waits on that loop; the rest of its line starts. The journal
  prints a waiting change only when its reason changed since the last
  tick, with the count that changed and the count that no longer wait.
- **One loop takes one slot** (`coding-loop/FR-2013`): the watch fits the
  lines it starts, not their changes, to the free slots; a slot whose
  directory is gone counts free and is made again when taken.
- **A host fault retries by rule** (`coding-loop/FR-2014`): a loop-database
  error is a platform crash; a platform crash newer than the change's own
  failure starts again under `coding-loop/FR-325`'s backoff and limit; a
  failure whose cause has since landed on the base retries once on it.
- **Shared pages merge at land** (`coding-loop/FR-2015`): an append-only
  page takes no exclusive path lock; a package-wide path lock narrows to
  the files the change's tasks name.
- **A kept claim lapses** (`coding-loop/FR-2016`): the watch's own claim
  kept at a stop lapses after `claim_lapse_hours`, and the change starts
  again from the stopped loop's branch.

Items a, b, f and the first two parts of c are on
`lane/lgloopsched-1204`; d, e and the last part of c are tasks.

## Impact

- `packages/lagrange_loop`: `Watch` (`decide/2`, `ran/3`, `summary/2`,
  `claimed/3`), `Store.LoopMove.leased/1`, `Crashes.class/3`, `Locks`,
  `mix lagrange.loop watch`.
- No migration; no person-facing screen.

## Metric

Over 7 days after the deploy, read as above: `start_refused` events (12-04:
about 20 an hour; target under 1 a day), the ticks where a free slot is
read as full (12-04: every tick; target 0), approved changes waiting on a
platform crash with no retry line (12-04: 98 per tick; target 0), and
journal lines per tick (12-04: about 650; target under 50).
