## Why

On 2026-11-19 the units `lagrange-lane-gate-lagrange-1` and
`lagrange-lane-gate-lagrange-2` ran for 2.4 and 3.2 hours after the ssh
clients that started them had gone away. Both seats stayed held, and every
lane's hand-back got exit 75 ("all 2 lane-gate seats of lagrange are
busy"). Read from `systemctl --user status` by the orchestrator, not a
timed measurement.

The entry script
holds a seat while its lock names a live pid
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:65-80`). It
traps HUP, INT and TERM and stops the unit then (lines 91-111), but an ssh
client that dies without a hangup reaching the script (a killed client, a
lost network, a non-tty session) leaves the script waiting on
`systemd-run --wait` (lines 185-193) with its pid alive. Nothing bounds
the unit's time, and the busy refusal names a holder's tree, client and
start but not how long it has held the seat (lines 82-90, 178).

## What Changes

- **A seat ends when its client leaves (`deployment/FR-433`).** While the
  gate runs, the script checks every 15 seconds that its ssh session is
  alive: the `sshd` process of the session exists and the script still has
  its original parent. When either is gone, it stops the unit,
  frees the seat within 60 seconds of the client leaving, and appends an
  `orphaned` line to the seat log.
- **A hard time limit from measured gate time (`deployment/FR-434`).**
  The unit runs with `RuntimeMaxSec` set to the larger of 20 minutes and 3
  times the p90 of the last 20 durations of that repository and gate in
  the seat's duration log, or 90 minutes with fewer than 5 durations. A
  unit stopped by the limit exits 124 with a line naming the limit, and the
  seat is freed.
- **The holder's age is shown (`deployment/FR-435`).** `lagrange-lane-gate
  REPO seats` and the busy refusal name for each holder its tree, client,
  start, age in minutes and limit. An entry that finds a holder past its
  limit reclaims the seat as a dead holder's.

## Non-Goals

- Changing seat counts, the load floor or ceiling, or the queue; those are
  `admit-every-gate-run-through-one-seat` and
  `route-heavy-runs-to-the-seat-that-finishes-first`.
- Bounding a quiet gate child inside the run;
  `bound-every-gate-wait` (testing/FR-1397, branch draft) does that for
  gatehouse children.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-433`, `deployment/FR-434` and
  `deployment/FR-435` (added).

## Metric

- Seat-hours held after the client left, per day: 5.6 on 2026-11-19
  (observed: 2.4 + 3.2 hours). Target under 0.05 (60 seconds per orphan).
- Hand-backs refused with exit 75 while a seat's client was gone: no
  baseline; task 3.1 counts them as `MEASURED <date>`. Target 0.

## Impact

- `lagrange_host`: the `loop_host` role's `files/lagrange-lane-gate`
  (the session watch, the limit, the `seats` command, the duration log)
  and `templates/lane-gate.env.j2` (`LANE_GATE_LIMIT_FLOOR`,
  `LANE_GATE_LIMIT_FACTOR`, `LANE_GATE_LIMIT_DEFAULT`).
