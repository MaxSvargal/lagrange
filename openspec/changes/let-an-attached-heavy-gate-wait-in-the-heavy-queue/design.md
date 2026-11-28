## Context

The lane gate entry on the check host checks the load twice for a heavy
gate: once at the door, before it takes a seat
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:678-681`),
and again inside `mix gatehouse.heavy`, whose queue admits the run only under
the ceiling (`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:14-19`). The
door check came with `testing/FR-1348` and `deployment/FR-449`. For the
heavy-run router it is a signal: approved `deployment/FR-533` keeps exit 75
for attached entries because the router reads it to try another seat. For a
caller that only wants its gate run, it turns the queue's ordered wait into a
refusal the caller must repeat.

A lane-gate heavy gate runs in two units, not one. The entry starts the seat
unit `lagrange-lane-gate-REPO-N` in `lagrange-runs.slice`
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:756-766`),
whose `mix gatehouse.heavy -- mix prepush` enqueues the run and waits on it.
The queue's runner starts the run itself as `gatehouse-heavy-ID` in
`heavy.slice`
(`packages/gatehouse/lib/gatehouse/heavy_run/queue/runner.ex:36-57`), with the
waiter's environment, so the heavy unit carries `LANE_GATE_EXIT`, the path of
the seat lock's exit file
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:761`).
Every end of the entry goes through `cleanup`, which stops the seat unit only
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:476-480`)
and removes the seat lock (`:491`).

## Evidence

MEASURED 2026-11-23, read only, on 130.17.17.61 (dev2):
- `~/orch/prepush-drafts-1123.log` line 1: `lagrange-lane-gate: load 41.77 at
  or over the ceiling 32 of 32 cores; the host is busy`, then `exit=75`, for an
  attached `lagrange-lane-gate lagrange prepush`.
- `~/orch/gate-when-quiet.sh` (2026-11-23 03:55 MSK) is the hand-made wait: it
  reads 178's five-minute load over SSH every 60 s for up to 180 minutes and
  starts the two attached prepushes once the load is under 26.
  `~/orch/gate-when-quiet.log`: `start at load 25.04 2026-11-23T00:57:20Z`.
- Once past the door, both runs queued in the heavy queue:
  `~/orch/prepush-person-1123a3.log` line 3 `heavy run 1795395451647768-4ac9:
  queued`, `exit=0`; `~/orch/prepush-drafts-1123b.log` line 3 `heavy run
  1795395513037009-8f8f: queued`.
- `~/orch/prepush-drafts-1123b.log` (558 lines, last written 07:57:45 MSK):
  line 1 `lane-gate: seat 1 of lagrange runs tree 981b2f68...`, the last
  output a dependency compile (`==> lagrange_canvas`), two `SIGTERM received -
  shutting down` lines at 07:57:43, line 557 `lane-gate: seat 1 of lagrange ran
  over its wall time of 14400 s; stopped`, then `exit=124`.
- `/usr/local/bin/lagrange-lane-gate` on `gate@178.172.172.255`, read with
  `ssh cat` (769 lines) on 2026-11-23 twice, equals the file on `origin/main`
  (`diff` printed nothing). Its door check is at lines 666-676 and its
  `cleanup` at lines 458-492 in both.

MEASURED 2026-11-23 on 178, read only with `ssh` (`cat`, `systemctl --user
list-units`), no mix:
- `~/.local/state/gatehouse/queue-47047/1795395513037009-8f8f.json`:
  `"cwd":"/home/gate/lane-gate/lagrange"`, `"command":["mix","prepush"]`, its
  `env` names `LANE_GATE_EXIT`, `"enqueued"` 00:58:33Z, `"admitted"`
  01:40:29Z, `"ended"` 05:20:31Z, `"ended_by":"signal"`, `"exit":143`,
  `"abandon_after_s":300`.
- The lane gate stopped the run at 04:57:43Z (07:57:43 MSK). The heavy run
  ended 1368 s (22.8 min) later, by a signal. From enqueue it ran 261 min
  (4 h 21 min). 42 minutes of the 14400 s wall time went on the queue wait
  before admission (D2).
- At about 08:30 MSK three other `gatehouse-heavy-*` units were active, each with
  `-pa` paths under a lane-gate seat clone (`/home/gate/lane-gate/lagrange`,
  `.../resher`, `.../resher-2`), so the heavy units of lane-gate runs are
  common and named by their directory.

REPORTED 2026-11-23 by the orchestrator: the two load refusals were at load
34 and 53. The heavy unit `gatehouse-heavy-1795395513037009-8f8f.service` was
running `mix gatehouse.compile_connected` in `/home/gate/lane-gate/lagrange`
and held the build lock. The next prepush on the seat printed `Waiting for
lock on the build directory (held by process 765360)` until the orchestrator
stopped the unit by hand.

## Goals / Non-Goals

Goals: a caller that asks waits in the queue that already orders heavy runs,
with a bound and a line that says it waits; and a lane-gate run that ends
takes its heavy run, its seat and its build lock with it. Non-goals: light
gates, detached runs, `lagrange-lane-gate cancel` and the stale-seat claim
(draft `cancel-a-lane-gate-run-and-free-its-seat`), and the loop's fallback,
listed in the proposal.

## Decisions

### D1. `--wait` skips the door's load check (`deployment/FR-560`)

The switch is parsed beside `--detach`
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:73-75`).
The `if ! light_gate "$gate"` branch at lines 671-674 refuses as today
unless the claim is attached and passed `--wait`; then it prints the waiting
line and goes on. The seat rules above it (all seats held,
`deployment/FR-527`) run before this point and stay. Alternative: skip the
check for every attached claim (rejected: it would take exit 75 from the
router, against approved `deployment/FR-533`). Alternative: wait at the door,
before the seat, polling the load (rejected: it loses the queue's order and
the aging of `testing/FR-1408`, and repeats what the queue does).

### D2. The wall time counts from admission (`deployment/FR-560`)

Today the deadline is set when the unit starts (lines 741-742). A run that
waits in the queue reaches its wall time while waiting: the 8f8f run spent
42 of its 240 minutes before admission. The unit gets `RuntimeMaxSec` of the
wall time plus `LANE_GATE_LOAD_WAIT_S` plus the grace, and the watchdog sets
its deadline when the run log first shows the queue's admission line `heavy
run ID: running`. No such line exists today: `mix gatehouse.heavy` prints
only `heavy run ID: queued` and then waits
(`packages/gatehouse/lib/mix/tasks/gatehouse.heavy.ex:150-153`), so it gains
one line printed when `Queue.wait/2` sees the ticket `running`. Before that
line, the bound is `LANE_GATE_LOAD_WAIT_S`.

### D3. The load-wait bound ends the run as busy (`deployment/FR-560`)

Past `LANE_GATE_LOAD_WAIT_S` with no admission line, the entry stops the run
as for any early end (D5), which cancels the queued ticket, frees the seat
and exits 75 with the waiting line. A client that treats 75 as "busy" keeps
working.

### D4. The seat lock records the heavy run id (`deployment/FR-561`)

The watchdog, which already reads the run log every poll (5 s), writes the
id of the first `heavy run ID: queued` line to `$lock/heavy`. A run that
enqueues nothing has no such file, and its end cancels nothing.

### D5. Every early end cancels the heavy run before the lock goes (`deployment/FR-561`)

In `cleanup`, after the seat unit is stopped (the branch at lines 469-473,
taken only when the unit was still running, so a run that ended by itself
skips it) and before the lock is removed at line 491, the entry runs `mix
gatehouse.heavy cancel ID --note "lane-gate seat N of REPO stopped: REASON"`
in the first clone, as the `heavy` subcommand runs `mix gatehouse.heavy`
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:99-113`),
under `timeout 60`. The queue's cancel stops the command and every process it
started and frees the heavy seat (`Gatehouse.HeavyRun.Queue.cancel/2`,
`testing/FR-1355`). If `gatehouse-heavy-ID` is still active after that, the
entry stops it with `systemctl --user stop`. REASON is the end line the traps
at lines 499-500 set (wall time, gone client), else the exit status the traps
at lines 496-498 give (hang-up, interrupt, termination). Removing the lock last means the next claim
cannot take the seat while a process of the stopped run still holds the
clone's build lock. Alternative: let the waiting `mix gatehouse.heavy`
cancel its ticket when it gets SIGTERM (rejected as the only fix: the
systemd stop after the grace is a SIGKILL, which no handler sees, and the
entry is the one that knows why the run ended).

### D6. Each claim reaps heavy units of ended lane-gate runs (`deployment/FR-561`)

At each claim, beside `reclaim` (lines 185-197), the entry lists the active
`gatehouse-heavy-*` units of the account and reads each unit's
`LANE_GATE_EXIT` from `systemctl --user show -p Environment`. A unit whose
value is a seat lock of REPO that no longer exists, or whose lock's `heavy`
names another id, is cancelled as in D5 with the note `its lane-gate run has
ended`, and the lane gate log names it. A unit with no `LANE_GATE_EXIT` (a
loop host prepush, a routed claim) is never touched, nor is one whose lock is
live and records its id or no id yet. This catches a run whose entry was
killed before its `cleanup` ran. It also covers what draft `deployment/FR-543`
leaves out: a heavy run whose process is still alive after its lane-gate run
ended.

## Risks / Trade-offs

- A waiting run holds a lane-gate seat. With 2 seats per row and the light
  seat of `deployment/FR-527`, a second heavy run is still refused at once,
  and precommits keep their seat.
- `mix deps.get` runs before the queue wait, on a loaded host. It is light
  and the seat's dependencies are usually current.
- The cancel boots Mix in the first clone during `cleanup`, up to 60 s. The
  end of the run is that much later; `RuntimeMaxSec` keeps its grace of 300 s.
- A heavy run another seat claimed for this one (`testing/FR-1350`) runs
  under its own lease, not this seat's lock, and carries no `LANE_GATE_EXIT`
  of this host, so D6 leaves it alone.

## Forward review

### Related changes
- Approved `queue-a-detached-lane-gate-run-instead-of-refusing-it`
  (`deployment/FR-533` to `FR-535`): detached runs queue there, attached
  refusals stay for the router, and a VM in no unit is reaped there.
- Draft `cancel-a-lane-gate-run-and-free-its-seat` (`deployment/FR-541`,
  `FR-543`): `cancel` and the stale-seat claim cancel the heavy run there.
  D5 and D6 use the same `mix gatehouse.heavy cancel`. If both land, the
  claim-time reap of D6 and FR-543 can share one function.
- Approved `compare-both-seats-load-per-core-before-a-refused-gate-falls-back`
  (`coding-loop/FR-1503`).
- Approved `admit-every-heavy-ticket-on-the-recorded-seat-count`
  (`testing/FR-1526`): the queue this change relies on admits by one seat
  count.
- Approved `bound-every-gate-wait` (`testing/FR-1397`): every wait has a
  bound; D3 is that bound for this wait, and D5 bounds the cancel.

### Options
Wait in the queue on request (chosen); wait for every attached claim (D1,
rejected); keep the refusal and have every client retry (today, rejected: the
orchestrator wrote a script for it). Cancel from the entry plus a claim-time
reap (chosen); a SIGTERM handler in the waiter only (D5, rejected).

### Load and time budget
One `grep` of the run log per watchdog poll (5 s); one `mix gatehouse.heavy
cancel` per early end; one `systemctl list-units` per claim.

### Complexity
About 60 lines of shell in one file and one printed line in
`mix gatehouse.heavy`.

### Resource bounds
`LANE_GATE_LOAD_WAIT_S` bounds the wait, the wall time bounds the run, 60 s
bounds the cancel.

### Recursion and re-entry
The cancel runs `mix gatehouse.heavy`, not the lane gate, so no entry starts
another.

### Failure and degraded mode
A cancel that times out falls back to stopping the unit. A unit that cannot
be stopped is named in the run log, and the next claim's reap tries again.

### Security and tenancy
The reap acts only on the account's own user units and only on those that
name a lock of this repository.

### Public interface
The `--wait` switch, three output lines (the waiting line, `heavy run ID:
running`, `stopped heavy run ID`), and the settings `LANE_GATE_LOAD_WAIT_S`
and `LANE_GATE_STOP_HEAVY`.

### Observability
The waiting line, the queue's own `heavy run ID: queued` line, the stop line
in the run log, the cancel note in the ticket, and the reap line in the lane
gate log.

### Second and third step
Let the loop host's `lagrange-prepush` tie its heavy runs to its units the
same way.
