## Context

A ticket's runner is a process of the lane-gate unit that started it, with
that unit's environment. A converge that changes `GATEHOUSE_HEAVY_RUNS`
reaches only runners started after it, and one head with the old count holds
every later ticket in the strict order of `testing/FR-1239`.

## Decisions

### D1. The queue records its seats (FR-1526)

Options: (a) read the count from the env file at each pass: ties gatehouse to
the lane-gate's file; (b) let the head skip ahead: breaks first come, first
served; (c) a seat record beside the queue, written by a runner that names a
count, read by one that does not. (c): one source for the queue, gatehouse
alone, and a host whose runners never name a count keeps one seat.

The record is `seats.json` beside the tickets, written under the queue lock.
A runner whose environment names no count and finds no record uses 1.

### D2. Why the bound did not end pid 2754488

Not yet known. Task 1.1 reads it on the check host, read only, and records
the answer under Measurements. Candidates to check: the holder took the seat
through a door other than `hold/3` (so no watchdog started), or the watchdog's
root was not the prepush's process tree.

## Measurements

- MEASURED 2026-11-22 on 178: see the proposal, Why. The cause of the missed
  bound is open (task 1.1).

## Reuse Record

- `Gatehouse.HeavyRun.Queue` lock and ticket files for the record.
- `Gatehouse.HeavyRun.seats/0` for the ports, fed the recorded count.
