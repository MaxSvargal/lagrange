## Why

On 2026-12-30 a landing started at 17:31 sat about 15 minutes in one ssh to the first check host, at load 32 on 16 cores, and asked no other host in that time. `lagrange-mix` sends the second claim of a landing to the first host with `--wait` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:859`), and the lane gate holds that claim for up to `LANE_GATE_LOAD_WAIT_S`, 7200 s. A landing the first host refuses for its seats is worse off: the gate holds even the first claim, with no bound (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:2757`), so a free second host is never asked.

The same line of work left a fault in the shim: with no check host, a run that has to wait for room ends at once with `hold: unbound variable` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:325`).

## What Changes

- **`deployment/FR-12308`**: a landing with several check hosts asks each of them at every poll and starts on the first with room. Its ticket (`deployment/FR-12262`) is its place on each host, and holds the lane checks back there as a waiting landing does.

## Non-Goals

- The order of the check hosts: the primary is still asked first.
- The wait with one check host (`deployment/FR-12302`, `coding-loop/FR-2229`).
- A second queue: the place is the ticket the lane gate already keeps.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: ADDED `deployment/FR-12308`, which narrows `deployment/FR-12302` to a loop host with one check host.

## Impact

- `lagrange_host`: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix` and `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`.

## Consumers

- Every product whose landings run on more than one check host.
  Cost: a waiting landing holds the lane checks back on each host it waits on, and for up to `LANE_GATE_TICKET_S` (90 s) after it started on another. Each poll sends its bundle to each host.
  Escape hatch: one host in `LAGRANGE_MIX_HOST` gives the wait on that host; `LANE_GATE_LAND_HOLD_S=0` ends the hold on other repositories.
- The operator converges the check hosts before the loop hosts. A check host from before this change still holds the first claim of a landing it has no seat for.

## Metric

| Item | Baseline (MEASURED 2026-12-30) | Target |
|---|---|---|
| Longest time a waiting landing leaves a check host unasked | about 15 min | under 1 min |
