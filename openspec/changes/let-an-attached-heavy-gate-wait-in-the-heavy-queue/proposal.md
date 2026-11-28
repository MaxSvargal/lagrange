## Why

An attached `lagrange-lane-gate REPO prepush` (or `step:NAME`) is refused at
the door with exit 75 whenever the host's five-minute load is at or over the
ceiling: the entry compares the load before it takes a seat
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:678-681`),
as its header promises
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:47-49`,
`testing/FR-1348`, `deployment/FR-449`). The copy installed on the check host
178 (`/usr/local/bin/lagrange-lane-gate`, read with `ssh cat` on 2026-11-23)
is the same file: `diff` against `main` printed nothing, and the check sits at
its lines 666-676.

A heavy gate that passes the door does not need that check. It runs inside
`mix gatehouse.heavy`
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:739-740`),
whose queue admits a run only under the same seat's load ceiling and ages a
head the load keeps back
(`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:14-19`,
`testing/FR-1348`, `testing/FR-1408`). For a caller that wants to wait, the
door check refuses the very wait the queue already does in order, so the
caller has to retry by hand and loses its place. The heavy-run router still
needs the refusal, so the wait is asked for, not imposed (approved
`deployment/FR-533`: "Attached entries keep exit 75, since the heavy queue's
router reads it").

On 2026-11-23 two attached prepushes from the orchestrator were refused at
the door (load 34 and 53 by the orchestrator's account, one log kept here at
load 41.77 over the ceiling 32) and were started again by a hand-made script
that polled the load over SSH every minute.

The second of those runs then showed the opposite fault: a run the lane
gate stops leaves its heavy run running. The entry's end stops only its own
seat unit (`cleanup`,
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:465-499`,
the stop at `:469-473`), on every way it ends: the wall time (`:500`, exit
124), a gone client (`:499`, exit 129) and a hang-up or signal (`:496-498`).
But the heavy run is not in that unit. `mix gatehouse.heavy` enqueues it,
and the queue's runner starts it as a user unit of its own,
`gatehouse-heavy-ID` in `heavy.slice`
(`packages/gatehouse/lib/gatehouse/heavy_run/queue/runner.ex:36-57`). Stopping
the seat unit ends only the waiting client; a queued ticket nobody waits on
is dropped (`testing/FR-1410`), but a running one is not. On 2026-11-23 the
lane gate stopped the Lagrange prepush on seat 1 at its wall time of 14400 s,
and its heavy run went on for another 22.8 minutes, 261 minutes from enqueue
in all, holding the seat clone's build lock, until the orchestrator stopped
the unit by hand. The next prepush on that seat waited on the lock. The
queue can already end a running run with everything it started
(`Gatehouse.HeavyRun.Queue.cancel/2`,
`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:248-288`); the lane gate
just never asks it to. The measurements are in design.md, `## Evidence`.

## What Changes

- **`deployment/FR-560`: an attached heavy gate that asks to wait waits in
  the heavy queue instead of being refused for load.** With `--wait`, a
  `prepush` or `step:NAME` run attached to its client skips the door's load
  comparison. It takes a seat under the existing seat rules (every seat held
  and the light seat of `deployment/FR-527` still refuse with exit 75), prints
  one line saying the load is over the ceiling and the run waits in the queue,
  and waits in `mix gatehouse.heavy`'s queue (`heavy run ID: queued`). The
  queue prints `heavy run ID: running` when it admits the run, and the wall
  time of `deployment/FR-448` counts from that line. The wait is bounded by
  `LANE_GATE_LOAD_WAIT_S` (default 7200 s): past it the run ends with exit 75
  and a line naming the wait. Without `--wait`, an attached claim keeps exit
  75 for the router.
- **`deployment/FR-561`: stopping a lane-gate run stops its heavy run, and a
  heavy run whose lane-gate run has ended is reaped.** The entry records the
  heavy run id from the run log. Whenever it ends a run it did not see finish
  (wall time, gone client, hang-up, a signal), it cancels that heavy run
  through the queue in the same step (`mix gatehouse.heavy cancel ID --note`),
  then stops `gatehouse-heavy-ID` if it is still active, and only then
  removes the seat lock, so the seat and the clone's build lock are free
  together. Each claim also reaps every active heavy unit started from a
  lane-gate run (its environment names `LANE_GATE_EXIT`) whose seat lock is
  gone or held by another run, with a line in the lane gate log.

## Non-Goals

- A light gate (`precommit`, `precommit-step:NAME`): its idle-core floor and
  the aged-run hold stay as they are; a light run never waits in the queue.
- A detached run: approved `queue-a-detached-lane-gate-run-instead-of-refusing-it`
  (`deployment/FR-533`, `deployment/FR-534`) already queues it instead of
  refusing it.
- `lagrange-lane-gate REPO cancel` and a claim that frees a stale seat: draft
  `cancel-a-lane-gate-run-and-free-its-seat` (`deployment/FR-541`,
  `deployment/FR-543`, branch `draft/lane-gate-cancel-1122`) cancels the
  seat's heavy run there. FR-561 covers the entry's own ends and a heavy run
  that is still alive, which FR-543/S2 keeps today. FR-561 reaps a live heavy
  run only when its lane-gate run has ended.
- A gate VM in no unit at all: approved `deployment/FR-535`.
- How the loop reacts to a refusal: approved
  `compare-both-seats-load-per-core-before-a-refused-gate-falls-back`
  (`coding-loop/FR-1503`, branch `draft/route-178-1122`).
- How many heavy runs a seat admits at once and which seat a run goes to:
  `route-heavy-gates-by-their-duration-at-the-seats-load` (draft, same
  branch as this one).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-560` and `deployment/FR-561` (added). FR-560
  narrows the door refusal of `deployment/FR-449` and `testing/FR-1348` for
  an attached heavy claim that passes `--wait`. FR-561 extends the end of a run
  of `deployment/FR-446` and `deployment/FR-448` to the run's heavy unit.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`:
  the `--wait` switch, the door check, the wall-time start, one new setting,
  the heavy run id in the seat lock, the cancel in `cleanup`, and the reap at
  claim time.
- `packages/gatehouse/lib/mix/tasks/gatehouse.heavy.ex`: the line
  `heavy run ID: running` when the queue admits the run.
- `packages/lagrange_host/test/loop_host_lane_gate_load_wait_test.exs`,
  `packages/lagrange_host/test/loop_host_lane_gate_heavy_stop_test.exs` and
  `packages/gatehouse/test/mix/tasks/gatehouse_heavy_running_line_test.exs`
  (new).
- Hosts: a converge of the loop host role puts the script on 178.

## Consumers

- The orchestrator's attached prepushes to 178 (`gate-when-quiet.sh` today).
  Cost: add `--wait`. Escape hatch: leave it out.
- The heavy-run router's attached runs (`testing/FR-1347`). Cost: none; they
  pass no `--wait` and keep exit 75.
- Every lane-gate run that ends early. Cost: one `mix gatehouse.heavy cancel`
  in the first clone, bounded by 60 s. Escape hatch:
  `LANE_GATE_STOP_HEAVY=0` in `lane-gate-REPO.env` keeps today's end.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Attached heavy gates refused for load at the door, with `--wait` | 2 on 2026-11-23 (REPORTED, one log kept) | 0 |
| Hand-made load-wait scripts | 1 (`gate-when-quiet.sh`, 2026-11-23) | 0 |
| Heavy runs alive after their lane-gate run stopped | 1 for 22.8 min on 2026-11-23 (MEASURED) | 0 past the 60 s cancel bound |
| Hand stops of heavy units | 1 on 2026-11-23 (REPORTED) | 0 |
