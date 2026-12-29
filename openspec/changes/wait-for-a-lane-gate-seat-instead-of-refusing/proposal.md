## Why

On 2026-11-27 and 2026-11-28 the RESHER lane rs203-1127 asked the check host 178 for an attached lane-gate run with
`--wait` and got exit 75 66 times over about 5 h (design.md, `## Evidence`): `N idle cores of 64, below the floor of
32`, `all N lane-gate seats of resher are busy` and `4 detached runs of resher are queued for a seat before this one`.
The lane could only retry every 150 s, which is the sleep loop the 2026-11-27 18:35Z orchestrator rule forbids, and a
retry joins no queue, so each try started behind every detached run again.

The deployed script does what its approved changes say:

- `--wait` turns into a wait only for an attached heavy claim
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1030`), and only for the load ceiling
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1001`). `deployment/FR-560` keeps
  today's rules for a light claim
  (`openspec/changes/let-an-attached-heavy-gate-wait-in-the-heavy-queue/specs/deployment/spec.md:20`), and so does
  `deployment/FR-574`
  (`openspec/changes/admit-whole-suite-runs-one-at-a-time-and-say-the-place/specs/deployment/spec.md:9`).
- The idle core floor of a light claim and every seat held refuse in `refusal`
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:999`,
  `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1005`), detached runs queued ahead refuse
  any attached claim (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1058`), and an
  attached claim with a reason exits 75 at once
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1089`).
- Only a detached claim waits for a seat, in REPO's queue, in arrival order, bounded by `LANE_GATE_MAX_QUEUE_S`
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1072`).

Searched first (`--wait`, `FR-560`, `below the floor`, `seats are busy`, `queued for a seat` over `openspec/changes`):
`let-an-attached-heavy-gate-wait-in-the-heavy-queue` (approved, `deployment/FR-560`) and
`admit-whole-suite-runs-one-at-a-time-and-say-the-place` (approved, `deployment/FR-574`) wait on the load of heavy
claims only. `admit-every-gate-run-through-one-seat` (approved, `gates/FR-057`) puts every waiting run of a machine in
one ticket queue, as the end state; this change is the lane-gate step towards it and adds no second queue: it reuses
the seat queue the detached claims already use. `queue-a-detached-lane-gate-run-instead-of-refusing-it` (approved,
`deployment/FR-533`) built that queue and says an entry started without `--detach` refuses with exit 75
(`openspec/changes/archive/2026-12-29-queue-a-detached-lane-gate-run-instead-of-refusing-it/specs/deployment/spec.md:26`); this change
makes `--wait` the second way into it and leaves that rule for an attached claim without `--wait`. None of them makes
an attached `--wait` claim wait for a seat.

## What Changes

- **`deployment/FR-1612`: an attached claim with `--wait` waits for a seat in REPO's queue instead of exit 75.** When
  `refusal` names a reason (idle core floor, every seat held, heavy gates holding all but the light seat, an aged heavy
  run) or detached runs are queued ahead, an attached claim of any gate that passed `--wait` enters REPO's seat queue as
  a detached claim does, stays attached, prints `lagrange-lane-gate: run ID of REPO queued P: REASON` once and again at
  most every 60 s when the place or the reason changes, and runs on its seat when `may_claim` admits it. A wait over
  `LANE_GATE_MAX_QUEUE_S` ends with exit 75 and the expired line of a detached run. A client that hangs up while queued
  leaves the queue. Without `--wait` an attached claim keeps exit 75 (`deployment/FR-533`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-1612`. It widens the wait of `deployment/FR-560` from the load of a heavy claim to
  the seat admission of every attached `--wait` claim, and leaves the heavy queue wait of `deployment/FR-560` as it is.

## Non-Goals

- The one machine queue of `gates/FR-057`; this change keeps the per-repository seat queue.
- The floor and ceiling numbers, and the admission by CPU pressure of `deployment/FR-1586`.
- The heavy-run router's refusal reading (`deployment/FR-533`): the router passes no `--wait`.

## Metric

- Attached `--wait` calls that exit 75 before `LANE_GATE_MAX_QUEUE_S`: 66 of 66 for rs203-1127 on 2026-11-27/28, target
  0. Falsified by a lane log with an exit 75 of an attached `--wait` call that waited less than the queue bound.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`: the claim's refusal branch, the queue
  loop and its place line, the hang-up end of a queued attached claim.
- `packages/lagrange_host/test/loop_host_lane_gate_seat_wait_test.exs` (`:local_play`, new): four scenarios.
- Package `lagrange_host`. No app, resource or Elixir module changes.

## Consumers

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`: lanes and trains of Lagrange and
  RESHER that call the 178 lane gate attached with `--wait`.
  Cost: a queued attached claim holds its ssh session open while it waits, up to `LANE_GATE_MAX_QUEUE_S` (3600 s).
  Escape hatch: omit `--wait` for today's exit 75, or use `--detach` and `attach ID`.
