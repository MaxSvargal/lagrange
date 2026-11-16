## Why

On dev1 the prepush slice has ten times the CPU weight of the loop's
`app.slice`, yet prepush b0216ad8 (2026-11-16) ran `affected` for 5,237 s
mostly on one lane and printed "held there by idle cores". The lane
runner counts the host's idle cores (`testing/FR-1242`), and on a host at
load 50 on 16 cores that count is near zero, even though the kernel would
give the prepush most of the machine the moment it asked. The run used
about 2.2 cores on average (design.md, Evidence).

## What Changes

- **Lanes count the cores the run is owed.** When the run's control group
  carries a CPU weight, the lane runner counts as free the larger of the
  host's idle cores and the run's weighted share of the cores less what
  its own group uses now (`testing/FR-1312`).
- **Other steps yield to the lanes.** While `affected` has a lane running
  or waiting, the processes the other steps of the same gate start run at
  a lower CPU priority, so static steps that overlap the suites (as
  `testing/FR-1124` lets them) take the cores the lanes leave
  (`testing/FR-1313`).

## Non-Goals

- The memory side of lane admission (`testing/FR-1242`) and the database
  bound (`testing/FR-901`): unchanged; memory still caps the lane count.
- The slice weights themselves, set by the `loop_host` role.
- Which tests are selected (`select-tests-by-the-functions-they-reach`).
- A machine without control group weights, such as a developer Mac: it
  keeps the idle-core count.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1312` and `testing/FR-1313` (added).

## Metric

- Cores an `affected` step of a dev1 prepush uses on average: about 2.2
  in b0216ad8; target at least 8 while lanes wait and memory allows.
  ESTIMATE, not measured: a wide `affected` like b0216ad8's falls from
  5,237 s to 1,300 to 2,000 s, about 55 to 65 minutes saved; a narrow
  run after node closure saves a few minutes. Falsified by a dev1 prepush
  log whose progress line shows lanes waiting with memory to spare while
  the reported free cores are under the weighted share less the group's
  own use (`testing/FR-1312/S1`).

## Impact

- gatehouse: `Gatehouse.Budget` (the share reader beside `idle_reader/1`),
  `Gatehouse.Tests.Lanes` (admission and the progress line),
  `Gatehouse.Gates` (the lower priority for other steps).
- lagrange_host: no role edit; the slices already carry the weights.
- No product edit: RESHER, Axonn and Reelsberry prepush runs on dev1 get
  it with the package.
