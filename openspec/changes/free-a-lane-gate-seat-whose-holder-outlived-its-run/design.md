## Context

A lane-gate seat is a lock directory, `lane-gate-REPO-N.lock`, which an entry takes in `take_seat`. It holds the
entry's `pid`, its session in `client`, `started`, `gate`, `key` and, once the run ends, `exit`. A claim reclaims a seat
whose holder is dead (`reclaim`). It frees a live holder only through `stale` and `free_holder`: TERM, a grace, then
KILL and the lock removed. Before this change that happened only when every seat was held.

## Goals / Non-Goals

Goals: a seat is free at most its gate's wall time plus the grace after its start, for every gate kind, whatever else
is free. A holder whose run ended exits by itself. Non-Goals: see proposal.md.

## Decisions

### D1. Every claim sweeps stale holders

`free_stale` runs right after `take_claim` and `reap_heavy`, before a run is joined or a refusal is computed. It also
runs on each retry of a queued detached run. It frees each seat `stale` names. The existing calls in `refusal` and in
the claim stay; after the sweep they find nothing. The sweep runs under the claim lock, as those calls did.

Rejected: calling `stale` from `holders` or `other_held` only. The queue line, `other_held` and `may_claim` would each
need it, and a stale seat would still be counted by the others.

### D2. A gone session gets the orphan mark

A holder whose `client` names a dead pid, whose parent is pid 1 and whose `clients/` has no live entry with a live
session has lost every client. Its watchdog would have written `orphaned`. When the watchdog is gone too, the claim
writes it, so the holder is freed `LANE_GATE_ORPHAN_S` after the first claim that sees it. A detached holder records
the user manager as its session, which lives, so it is never marked. A rerun inside the orphan time still joins the
run (`deployment/FR-446/S2`).

Rejected: removing `client` when the session goes. The no-client test would then free the holder at once, with no
orphan time for a rerun to join.

### D3. The holder records its bound

At the unit's start the entry writes `bound` to its lock: its wall time, or for a run that may wait in the heavy queue
(`deployment/FR-560`) the wall time plus `LANE_GATE_LOAD_WAIT_S`, the same sum its `RuntimeMaxSec` holds less the
grace. `stale` reads `bound`, else the wall time of the lock's gate (`gate`, else `key`). Before this change a waiting
heavy run could be judged by the wall time alone. That was rare while only a full house called `stale`. With D1 it
would happen on every claim. When `deployment/FR-576` is built, its `deadline` file replaces `bound`.

### D4. A run's recorded exit ends its holder

The unit's command writes its exit to `$lock/exit` as its last act. The watchdog checks that file every poll. Once it
has stood for `LANE_GATE_GRACE_S` while the entry still runs, the watchdog sends the entry TERM every poll, as it does
with ALRM and USR2. The TERM trap reads `$lock/exit`. When it holds a code, the entry exits with it and appends
`lane-gate: seat N of REPO ended after its run exited C`; otherwise it exits 143 as before. A cancel keeps its 130. A
run whose command wrote its exit has ended, so `cleanup` does not cancel its heavy run.

### D5. The end's waits are bounded

In `cleanup`, `systemctl --user stop` runs under `timeout GRACE` when `timeout` is installed. After `kill "$child"`
the entry polls `systemd-run` for at most the grace, then sends it KILL and reaps it. This is the `wait "$child"`
bound of `deployment/FR-575` D3. The copier and the watchdog exit at their next poll once `kill -0` of their entry
fails, so a holder that `free_holder` KILLs leaves no sleeping child that holds the session's output
(`deployment/FR-562`, first half).

## Evidence

1. The orchestrator's record of the 2026-11-27 hold on 178 (brief of lane seatstale-1127): lock gate
   `precommit-step:affected`, `started` 1795782493 (`date -u -d @1795782493` gives 2026-11-27T12:28:13Z). The run log
   ends at 13:33:14Z with `SIGTERM received - shutting down` and `Writer crashed (:epipe)`. The holder bash had parent
   1, ran in a session scope and not in a unit, kept a child in a sleep loop, and its lock held `client`. The
   orchestrator ended it at 19:50Z. Every lagrange train in between got exit 75 with `detached runs are queued for a
   seat before this one: seat 1 ... since 12:28:14Z`.
2. The roles' defaults give a precommit wall time of 3600 s
   (`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:149`). The grace is 300 s, the script's
   default, because the settings template writes none
   (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/lane-gate.env.j2:10`). 12:28:14Z plus 3900 s is
   13:33:14Z, the last line of the run log: systemd's `RuntimeMaxSec`, not the entry, stopped the unit.
3. The report of lane seataff-1127 on dev1 (18:50Z) names only seat 1 in the refusal while 178
   served runs on seat 2 and seat 4. So other seats were free, and `stale` was never called for seat 1.
4. A shell harness of the entry on dev1 (seatstale-1127-work/h.sh in the lanes directory, the stubs of
   `packages/lagrange_host/test/loop_host_lane_gate_hangup_test.exs`): on main's script the scenarios of
   `deployment/FR-1605/S1` to `S3` and `deployment/FR-1606/S1`, `S2` fail. In S1 and S2 the stuck `systemd-run` keeps
   the entry and, after the harness KILLs it, a copier loop alive. On this change's script all five pass, with
   `deployment/FR-446/S1`, `S2`, `S3` and `deployment/FR-448/S1` as guards.

## Risks / Trade-offs

- **A sweep under the claim lock can wait one grace per stale seat** in `free_holder`. That was already so for the
  full-house case. A claim waiting on the claim lock gives up after 360 s with 75.
- **A gone session is judged from the first claim that sees it.** With no claims the mark is not written. The holder
  then waits for its bound, which D1 checks on the next claim anyway.
- **`timeout` is absent on macOS.** There the unit's stop is not bounded, as before. The wait for `systemd-run` is
  bounded on every host.
