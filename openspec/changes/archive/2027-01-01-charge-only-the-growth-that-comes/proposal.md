## Why

MEASURED 2027-01-01 12:51 to 12:59 MSK on the loop host (`lagrange-runs.slice` with a limit of 47104 MB): one seat run was admitted and 12 to 16 runs waited, three landings and a proof of main among them, with 23 to 27 GB of `MemAvailable` and a memory pressure of 0. Two counts held them off for memory that nothing was going to take:

- `recorded_mb` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1829`) leaves out the largest of three rows or more only where it reads the rows of the exact gate. A new gate reads the rows of its kind: of the 19 rows of RESHER's `mix gatehouse.run` the 95th percentile is the largest, one cut run of 12149 MB, and the next one is 9474 MB.
- `units_due` in the same file, and `Gatehouse.HeavyRun.Room` (`packages/gatehouse/lib/gatehouse/heavy_run/room.ex:150`), count each idle loop short of a whole turn. Six loops of 131 to 424 MB owed 3832 MB after the reserve, though each of their turns asks for room itself before it starts (`packages/lagrange_loop/lib/lagrange/loop/room.ex:36`).

## What Changes

- **`deployment/FR-12301`** (modified): no percentile a run is counted at is the single largest of three rows or more, for the rows of the kind and of the repository's light runs as for those of the gate.
- **`testing/FR-12282`** (modified): a loop or an answer whose unit runs its VM beside a `sleep` that polls, and at most the client of a gate, has no shortfall. Any other unit is charged as before.

## Samples

`memory.stat` and the process names of each unit of the slice, every 6 s for 26 minutes from 13:03 MSK (247 readings, up to 6 loops and 12 lanes).

The rise of `anon` of a loop within 60 s of a reading:

| The unit runs | Readings | 95th percentile | Largest |
|---|---|---|---|
| one VM and a `sleep` that polls | 985 | 2 MB | 255 MB |
| anything else | 497 | 477 MB | 1468 MB |

A VM alone is no sign of waiting: one loop went from 168 to 1636 MB in about 20 s with no process beside it.

The turn: loops reached 1636 and 2660 MB. No reading caught an agent in a loop, so nothing measured allows less than 1536 MB.

The lanes: 12 units, 14671 to 26586 MB in all. Half of the last 400 runs took 313 s or less.

| Window | Largest rise of their sum | The formula charged then |
|---|---|---|
| 60 s | 2737 MB | 5947 MB |
| 120 s | 4588 MB | 5947 MB |
| 300 s | 6573 MB | 5947 MB |
| 600 s | 8688 MB | 9069 MB |

The worst rise over the charge was 1522 MB, inside the reserve of 4096 MB. The median of the kind stays.

## Non-Goals

- The memory limits, the reserve, the pressure bounds and the number of seats stay as they are.
- The 1536 MB of a turn and the rule for lanes stay: the samples below give no ground to change them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: MODIFIED `deployment/FR-12301`.
- `testing`: MODIFIED `testing/FR-12282`.

## Impact

- `lagrange_host`: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`.
- `gatehouse`: `Gatehouse.HeavyRun.Room` in `packages/gatehouse/lib/gatehouse/heavy_run/room.ex` and `Gatehouse.Budget` in `packages/gatehouse/lib/gatehouse/budget.ex`.
- Hosts: a converge of the check hosts and the loop hosts, and the runtime of the loops.

## Consumers

- The landings and lanes of a host whose loops wait: a landing starts as soon as the memory it needs is there.
  Cost: loops that start a turn within the same seconds share the reserve, which pays for two of them.
  Escape hatch: `LANE_GATE_MEM_RESERVE_MB` and `LANE_GATE_PEAK_MB_HEAVY` of the host's gate settings.

## Metric

| Item | Baseline (2027-01-01 12:59) | Target |
|---|---|---|
| Memory six waiting loops owe | 3832 MB | 0 MB |
| Mean the loops of the sample owe | 3347 MB | 1473 MB |
| A first `mix gatehouse.run` of a new gate of RESHER counts at | 12149 MB | 9474 MB |
