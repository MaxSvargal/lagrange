## Context

The lane gate entry on the check host checks the load twice for a heavy
gate: once at the door, before it takes a seat
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:671-674`),
and again inside `mix gatehouse.heavy`, whose queue admits the run only under
the ceiling (`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:14-19`). The
door check came with `testing/FR-1348` and `deployment/FR-449`, when the
queue's own admission was not yet trusted to hold an attached client. It
turns the queue's ordered wait into a refusal the caller must repeat.

## Evidence

MEASURED 2026-11-23, read only, on 130.17.17.61 (dev2):
- `~/orch/prepush-drafts-1123.log` line 1: `lagrange-lane-gate: load 41.77 at
  or over the ceiling 32 of 32 cores; the host is busy`, then `exit=75`, for an
  attached `lagrange-lane-gate lagrange prepush`.
- `~/orch/gate-when-quiet.sh` (2026-11-23 03:55 MSK) is the hand-made wait: it
  reads 178's five-minute load over SSH every 60 s for up to 180 minutes and
  starts the two attached prepushes once the load is under 26.
  `~/orch/gate-when-quiet.log`: `start at load 25.04 2026-11-23T00:57:20Z`.
- Once past the door, both runs queued in the heavy queue and ran:
  `~/orch/prepush-person-1123a3.log` line 3 `heavy run 1795395451647768-4ac9:
  queued`, `exit=0`; `~/orch/prepush-drafts-1123b.log` line 3 `heavy run
  1795395513037009-8f8f: queued`.
- `/usr/local/bin/lagrange-lane-gate` on `gate@178.172.172.255`, read with
  `ssh cat` (769 lines), equals the file on `origin/main` (`diff` printed
  nothing). Its door check is at lines 666-676 in both.

REPORTED 2026-11-23 by the orchestrator: the two refusals were at load 34
and 53; only the log above was kept on this host.

## Goals / Non-Goals

Goals: an attached heavy gate waits in the queue that already orders heavy
runs, with a bound and a line that says it waits. Non-goals: light gates,
detached runs, and the loop's fallback, listed in the proposal.

## Decisions

### D1. Skip the door's load check for an attached heavy gate (`deployment/FR-560`)

The `if ! light_gate "$gate"` branch at lines 671-674 gains the condition
`[ -n "$detached" ] || [ "${LANE_GATE_LOAD_WAIT_S:-7200}" = 0 ]`: only then
does it refuse. Otherwise it prints the waiting line and goes on. The seat
rules above it (all seats held, `deployment/FR-527`) run before this point
and stay. Alternative: wait at the door, before the seat, polling the load
(rejected: it loses the queue's order and the aging of `testing/FR-1408`,
and repeats what the queue does).

### D2. The wall time counts from admission (`deployment/FR-560`)

Today the deadline is set when the unit starts (lines 741-742). A run that
waits an hour in the queue would reach its wall time while waiting. The unit
gets `RuntimeMaxSec` of the wall time plus `LANE_GATE_LOAD_WAIT_S` plus the
grace, and the watchdog sets its deadline when the run log first shows the
queue's admission line `heavy run ID: running`. No such line exists today:
`mix gatehouse.heavy` prints only `heavy run ID: queued` and then waits
(`packages/gatehouse/lib/mix/tasks/gatehouse.heavy.ex:150-153`), so it gains
one line printed when `Queue.wait/2` sees the ticket `running`. Before that line, the bound is `LANE_GATE_LOAD_WAIT_S`.

### D3. The bound ends the run as busy (`deployment/FR-560`)

Past `LANE_GATE_LOAD_WAIT_S` with no admission line, the entry stops the unit
the way the client-gone path does (`deployment/FR-446`), which cancels the
queued ticket, frees the seat and exits 75 with the waiting line. A client
that treats 75 as "busy" keeps working.

## Risks / Trade-offs

- A waiting run holds a lane-gate seat. With 2 seats per row and the light
  seat of `deployment/FR-527`, a second heavy run is still refused at once,
  and precommits keep their seat.
- `mix deps.get` runs before the queue wait, on a loaded host. It is light
  and the seat's dependencies are usually current.

## Forward review

### Related changes
- Approved `compare-both-seats-load-per-core-before-a-refused-gate-falls-back`
  (`coding-loop/FR-755`): fewer exit-75 refusals now reach its comparison.
- Approved `admit-every-heavy-ticket-on-the-recorded-seat-count`
  (`testing/FR-1490`): the queue this change relies on admits by one seat
  count.
- Approved `bound-every-gate-wait` (`testing/FR-1397`): every wait has a
  bound; D3 is that bound for this wait.

### Options
Wait in the queue (chosen); wait at the door (D1, rejected); keep the
refusal and have every client retry (today, rejected: the orchestrator wrote
a script for it).

### Load and time budget
No new process. One `grep` of the run log per watchdog poll (5 s).

### Complexity
About 20 lines of shell in one file and one printed line in
`mix gatehouse.heavy`.

### Resource bounds
`LANE_GATE_LOAD_WAIT_S` bounds the wait, the wall time bounds the run.

### Recursion and re-entry
None: the entry starts one unit as today.

### Failure and degraded mode
A queue that never prints its admission line leaves the run at the load-wait
bound, exit 75, as today's refusal but later.

### Security and tenancy
No new input; the setting is read from the row's env file.

### Public interface
Two output lines (the waiting line, `heavy run ID: running`), one
setting `LANE_GATE_LOAD_WAIT_S`.

### Observability
The waiting line and the queue's own `heavy run ID: queued` line.

### Second and third step
Let a detached run wait the same way once the attached wait is measured.
