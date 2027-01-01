## Why

On the loop host 18 to 22 runs waited through the night of 2026-12-31 while 1 or 2 were admitted. Two causes stand in the lane gate as of main 3e6d05b342:

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:2106`: while one landing waits, every lane claim is refused before its memory is read, and the line `:2110` does the same for the account's other repositories. A landing that waits for 20 GB so holds back a format check of 2 GB that fits beside it.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:3357`: the exit of a run whose unit the kernel ended for memory is taken as it is, 1 or 129, and every reader takes it for a red of the code: a lane looks for a fault that is not there, and `mix lagrange.ship` names the branch red.

## What Changes

- **`deployment/FR-12315`** (added): a lane run that fits beside the memory the waiting landings need starts, for a measured time and with a free seat kept for each of them.
- **`coding-loop/FR-2229`**, **`deployment/FR-12302`**, **`deployment/FR-12308`** (modified): the hold on lane claims names that exception.
- **`deployment/FR-12307`** (modified): a run ended for memory exits 75 and its log names the limit.
- **`coding-loop/FR-10398`** (modified): the loop's classifier gives such a log to the harness, whatever the run printed before.
- **`coding-loop/FR-256`** (modified): `mix lagrange.ship` names a branch whose step had no verdict apart from the red ones.

## Non-Goals

- The reserve, the pressure bounds, the cost rule, the fixed fallbacks and the number of seats stay as they are.
- The exit code 1 that `admit-a-run-by-what-it-really-takes` kept for such a run ends here.
- A detached landing in the queue without a ticket holds no lane back, as before.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: ADDED `deployment/FR-12315`, MODIFIED `deployment/FR-12302`, MODIFIED `deployment/FR-12307`, MODIFIED `deployment/FR-12308`.
- `coding-loop`: MODIFIED `coding-loop/FR-2229`, MODIFIED `coding-loop/FR-10398`.
- `landing`: MODIFIED `coding-loop/FR-256`.

## Impact

- `lagrange_host`: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`.
- `lagrange_loop`: `packages/lagrange_loop/lib/lagrange/loop/verdict.ex` and `gate.ex`.
- `ops`: `ops/lib/ship.ex`, `ops/lib/land.ex`.
- Hosts: a converge of the loop hosts and the check hosts.

## Consumers

- The lanes of a host where a landing waits for memory: small checks run instead of waiting for it.
  Cost: a landing can wait longer by the measured time and one run's wall at most.
  Escape hatch: `LANE_GATE_LAND_SEATS` keeps more seats for landings.

## Metric

| Item | Baseline (2026-12-31) | Target |
|---|---|---|
| Runs that wait while 1 or 2 are admitted | 18 to 22 | those that do not fit beside the landing |
| Runs ended for memory that read as a red | all | 0 |
