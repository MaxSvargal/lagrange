## Why

An attached `lagrange-lane-gate REPO prepush` (or `step:NAME`) is refused at
the door with exit 75 whenever the host's five-minute load is at or over the
ceiling: the entry compares the load before it takes a seat
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:671-674`),
as its header promises
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:47-49`,
`testing/FR-1348`, `deployment/FR-449`). The copy installed on the check host
178 (`/usr/local/bin/lagrange-lane-gate`, read with `ssh cat` on 2026-11-23)
is the same file: `diff` against `main` printed nothing, and the check sits at
its lines 666-676.

A heavy gate that passes the door does not need that check. It runs inside
`mix gatehouse.heavy`
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:729-730`),
whose queue admits a run only under the same seat's load ceiling and ages a
head the load keeps back
(`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:14-19`,
`testing/FR-1348`, `testing/FR-1408`). The door check refuses the very wait
the queue already does in order, so the caller has to retry by hand and loses
its place.

On 2026-11-23 two attached prepushes from the orchestrator were refused at
the door (load 34 and 53 by the orchestrator's account, one log kept here at
load 41.77 over the ceiling 32) and were started again by a hand-made script
that polled the load over SSH every minute. The measurements are in design.md,
`## Evidence`.

## What Changes

- **`deployment/FR-560`: an attached heavy gate waits in the heavy queue
  instead of being refused for load.** For a `prepush` or `step:NAME` run
  attached to its client, the entry no longer compares the five-minute load
  with the ceiling at the door. It takes a seat under the existing seat rules
  (every seat held and the light seat of `deployment/FR-527` still refuse with
  exit 75) and the run waits in `mix gatehouse.heavy`'s queue, which prints
  `heavy run ID: queued` and admits it under the ceiling. The entry prints
  one line saying the load is over the ceiling and the run waits in the queue.
  The queue prints `heavy run ID: running` when it admits the run, the wall
  time of `deployment/FR-448` counts from that line, and
  the wait itself is bounded by `LANE_GATE_LOAD_WAIT_S` (default 7200 s): past
  it the run ends with exit 75 and a line naming the wait.

## Non-Goals

- A light gate (`precommit`, `precommit-step:NAME`): its idle-core floor and
  the aged-run hold stay as they are; a light run never waits in the queue.
- A detached run (`--detach`, `deployment/FR-482`): it keeps today's door
  check. A later change can let it wait the same way once this one is
  measured.
- How the loop reacts to a refusal: approved
  `compare-both-seats-load-per-core-before-a-refused-gate-falls-back`
  (`coding-loop/FR-755`, branch `draft/route-178-1122`). This change makes
  fewer refusals reach it.
- How many heavy runs a seat admits at once and which seat a run goes to:
  `route-heavy-gates-by-their-duration-at-the-seats-load` (draft, same
  branch as this one).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-560` (added). It narrows the door refusal of
  `deployment/FR-449` and `testing/FR-1348` for attached heavy gates and
  leaves the queue's own load admission (`testing/FR-1348`) as the one load
  check for them.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`:
  the door check, the wall-time start, one new setting and one line.
- `packages/gatehouse/lib/mix/tasks/gatehouse.heavy.ex`: the line
  `heavy run ID: running` when the queue admits the run.
- `packages/lagrange_host/test/loop_host_lane_gate_load_wait_test.exs` and
  `packages/gatehouse/test/mix/tasks/gatehouse_heavy_running_line_test.exs`
  (new).
- Hosts: a converge of the loop host role puts the script on 178.

## Consumers

- The orchestrator's attached prepushes to 178 (`gate-when-quiet.sh` today).
  Cost: none. Escape hatch: `LANE_GATE_LOAD_WAIT_S=0` in
  `lane-gate-REPO.env` keeps today's refusal at the door.
- Loop gates routed to the check host as attached `prepush` runs
  (`coding-loop/FR-729`). Cost: a refused run waits on 178 instead of falling
  back. Escape hatch: the same setting.

## Metric

| Item | Baseline | Target |
|---|---|---|
| Attached heavy gates refused for load at the door | 2 on 2026-11-23 (REPORTED, one log kept) | 0 |
| Hand-made load-wait scripts | 1 (`gate-when-quiet.sh`, 2026-11-23) | 0 |
