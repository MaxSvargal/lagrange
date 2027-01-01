## Why

On 2027-01-01 lanes of the loop host waited 2.5 hours for a check seat and got none. The queue told a run "a seat in about 104 min" and dropped it after 3600 s (`LANE_GATE_MAX_QUEUE_S`, `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:636`), and the run sent again went to the end: one fell from place 2 to 22, another expired at place 5. Two more faults sent the same tree again: only the first account could write the client's memory of its runs, and a pipe broken by a long queue ended a run with exit 1 before any test ran, which reads as a red.

## What Changes

- **`deployment/FR-534`** (modified): the bound of a queued run counts from the last time a client asked for it, so a run somebody waits on keeps its place and a run nobody asks for still expires.
- **`testing/FR-12290`**: the memory of `lagrange-lane-run` is open to every account of the repository's group; an account that cannot write it says so and keeps its own.
- **`deployment/FR-12314`**: a fault before the seat is exit 75, never 1, and a long queue is read to its end.

## Non-Goals

- The admission rules: the memory, CPU, load and seat refusals and the order of the queue stay as they are.
- An attached claim with `--wait` that waits in the queue: `wait-for-a-lane-gate-seat-instead-of-refusing` (`deployment/FR-1612`).
- Giving an expired run its old age back when it is sent again: with this change only a run nobody asked for expires.
- More seats.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: MODIFIED `deployment/FR-534`, ADDED `deployment/FR-12314`.
- `testing`: ADDED `testing/FR-12290`.

## Impact

- `lagrange_host`: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` and `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-run`.
- Hosts: a converge of the loop hosts and the check hosts, the check hosts first.

## Consumers

- The lanes and loops of a host whose check seats are full: a wait ends with a seat, not with a second place at the end.
  Cost: one empty file written per poll of an attached client.
  Escape hatch: `lagrange-lane-gate REPO cancel ID` drops a queued run at once.

## Metric

| Item | Baseline (seen 2027-01-01) | Target |
|---|---|---|
| Queued runs that expired while a client waited on them | at least 2, at places 2 and 5 | 0 |
| Longest wait of a lane that ended without a seat | 2.5 h | none |
