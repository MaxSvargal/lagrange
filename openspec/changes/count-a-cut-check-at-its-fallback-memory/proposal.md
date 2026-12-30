## Why

On 2026-12-30 the kernel of the check host 178 ended 31 of 107 RESHER check runs for want of memory, 22.7 hours of work (7 of 244 the day before). `lagrange-lane-gate` counts a run at the anonymous memory of the runs before it (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1781`). A run the kernel ends has a row too, with what it held at that moment: about 3800 MB, where a whole RESHER compile uses 5000 to 5700 MB. So each cut run lowers the expected memory, more runs start at once, and more are cut. A cut compile also leaves no manifest, so the next run of that seat compiles the whole product again.

## What Changes

- **`deployment/FR-12307`**: a run that was cut before its end counts at no less than the fallback of its gate.

## Non-Goals

- The memory reserve, the floor, the pressure bounds and the seat count (`deployment/FR-1586`, `deployment/FR-9337`).
- A build copied between seats (`deployment/FR-1523`): Mix compiles a build whose folder changed from the start, so a copy spares nothing without the renaming of a lane's build.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: ADDED `deployment/FR-12307`, which completes `deployment/FR-12301`.

## Impact

- `lagrange_host`: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`.

## Consumers

- Every product whose checks run on a lane-gate seat.
  Cost: after cut runs, fewer runs of the repository start at once until whole runs replace their rows.
  Escape hatch: `LANE_GATE_PEAK_MB_LIGHT` and `LANE_GATE_PEAK_MB_HEAVY` set the fallback a cut run counts at.

## Metric

| Item | Baseline (MEASURED 2026-12-30) | Target |
|---|---|---|
| RESHER check runs cut by the kernel in a day | 31 of 107 | under 3 of 100 |
