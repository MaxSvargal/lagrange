## Why

A heavy-run queue admits its tickets in strict order, the oldest first
(`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:747`, `next/1` at 1274),
and each ticket's runner counts the host's seats from its own environment
(`GATEHOUSE_HEAVY_RUNS`, `packages/gatehouse/lib/gatehouse/heavy_run.ex:421`).
A runner started before a converge changed the count keeps the old one, so one
head with the old count holds every later ticket on one seat while another
seat is free.

MEASURED 2026-11-22 18:56 to 19:05 MSK on the check host 178
(`gate@178.172.172.255`, 32 vCPU, load 4 to 5), read only, after its lane-gate
floor went to 10 (check-host-178 `346c278`):

- The route reported `1 held, 7 queued, 2 heavy seats`. "2 heavy seats" is the
  count (`GATEHOUSE_HEAVY_RUNS=2` in `lane-gate-*.env`), not two holders.
  Seats are ports 47047 and 47045. Only 47047 listened, held by pid 2754488:
  the gate account's own staging `mix gatehouse.run prepush --base main --json`
  in scope `lagrange-gate-c75688f9c455-1795350235`, record
  `since 2026-11-22T12:38:09Z`, alive and working (1.7 cores in a 10 s
  sample). 47045 was free.
- The 7 queued tickets of `queue-47047` are `step:precommit` (resher) and
  `step:tree_guards` (lagrange) lane-gate runs, every runner alive. The head,
  `1795353696370387-8907` (resher-5, runner pid 2863864, started 16:21 MSK),
  waited `seat 47047 held by mix prepush, pid 2754488, ... for 198 min`. Its
  environment has no `GATEHOUSE_HEAVY_RUNS`: its unit was started before the
  resher row's env carried it, so for it the host has one seat. The six behind
  it carry `GATEHOUSE_HEAVY_RUNS=2`, but admission is strictly the oldest
  ticket first, so all seven waited on one seat with the other free.
- The holder was past the bound of `testing/FR-1416` (180 min from 12:38Z,
  18:38 MSK) and still held at 19:04 MSK, although its tree `c75688f9c` carries
  `Gatehouse.HeavyRun.Bound` (`packages/gatehouse/lib/gatehouse/heavy_run/bound.ex`).
  Task 1.1 reads why.
- 3 tickets were `lost` and 4 `heavy-PORT` records name ports that are no seat
  (11770, 24139, 27721, 29956); none blocks anything.

This was found while extending the approved change
`name-every-heavy-seat-holder-and-bound-its-hold`, which is not edited. Its
requirements `testing/FR-1414` to `FR-1417` name and bound the holder; this
change makes the seat count one figure for the queue.

## What Changes

- **The queue's seats are one figure for every ticket** (`testing/FR-1526`).
  A runner takes the seat count and first port the queue recorded, not its
  own environment's, so a ticket started under another `GATEHOUSE_HEAVY_RUNS`
  neither blocks a free seat at the head nor overfills the host. The count is
  written beside the queue (`seats.json`) by the runner whose environment
  names it, and a waiting text names both the held seat and the count.
- Finds why the 180 minute bound did not end pid 2754488 (task 1.1).

## Non-Goals

- Ending pid 2754488. That is the owner's call.
- Letting the head skip ahead of older tickets (breaks `testing/FR-1239`).
- The 3 `lost` tickets and the 4 stray `heavy-PORT` records.

## Capabilities

- `testing`: `FR-1526` added.

## Impact

- `packages/gatehouse/lib/gatehouse/heavy_run/queue.ex` and `heavy_run.ex`
  (the seat record and its read), and a new test
  `packages/gatehouse/test/gatehouse/heavy_seat_count_test.exs`.
- No change to any approved change's files.
