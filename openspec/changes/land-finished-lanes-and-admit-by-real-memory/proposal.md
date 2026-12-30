## Why

On 2026-12-30 finished lanes of the check host waited for a person. The memory admission of `lagrange-lane-gate` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1791`) counts a run at its cgroup's `memory.peak`, which holds page cache the kernel gives back at once. Over 3000 runs a RESHER `mix compile` peaked at 4210 MB in the median and 6212 MB at the 95th percentile, while its anonymous memory was 3335 MB and 5178 MB. `mix gatehouse.openspec.task` peaked at 543 MB with 121 MB anonymous. The rule also takes the largest of the last five runs, so one run of 18369 MB held every later one off.

A landing the host refused ended at once, while small lane checks went on taking the memory it needed. The steward wrote the reason to its standard error, which nobody reads. A loop also started task 1.2 of a RESHER change, marked `[человек]`, and stopped it as a person's task. A seat with two warm slots reported 38 idle places it does not have.

## What Changes

- **`deployment/FR-12301`**: a run is expected to need the anonymous memory its gate used before, and one odd run does not set the figure.
- **`deployment/FR-12302`**: a landing's commands wait at the check host for its memory and cores, and no lane check of any repository of the account goes in before them for a bounded time.
- **`coding-loop/FR-12461`**: the steward keeps the whole output of its last landing in a file, and asks the orchestrator once when lanes were left for later for over an hour.
- **`coding-loop/FR-12462`**: a task that starts with `[person]` or `[человек]` is a person's.
- **`coding-loop/FR-12463`**: a seat counts no more places than its warm slots.

## Non-Goals

- A higher ceiling: the memory reserve, the memory floor, the pressure bounds, the room of `lagrange-runs.slice` and the seat count stay.
- Shared memory in the expected figure: no run was shown to need it, and the reserve holds it.
- What a run's row records (`testing/FR-1586`): the row has the anonymous memory already.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: ADDED `deployment/FR-12301`, which takes the place of the expected peak of `deployment/FR-1586`, and `deployment/FR-12302`.
- `coding-loop`: ADDED `coding-loop/FR-12461`, `coding-loop/FR-12462` and `coding-loop/FR-12463`.

## Impact

- `lagrange_host`: `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` and `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix`.
- `lagrange_loop`: `packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex`, `packages/lagrange_loop/lib/lagrange/loop/seat.ex`, `packages/lagrange_loop/lib/lagrange/loop/host_profile.ex` and `packages/lagrange_loop/lib/lagrange/loop/tasks.ex`.
- `gatehouse_openspec`: `packages/gatehouse_openspec/lib/gatehouse/open_spec/tasks.ex` and `packages/gatehouse_openspec/lib/gatehouse/open_spec/person_queue.ex`.

## Consumers

- Every product whose checks run on a lane-gate seat and whose lanes the steward lands.
  Cost: while a landing waits for the host, lane checks of the other repositories of the account wait too, at most `LANE_GATE_LAND_HOLD_S` (1800 s) for one landing.
  Escape hatch: `LANE_GATE_LAND_HOLD_S=0` keeps a landing's hold to its own repository; a run row without the anonymous figure is read by its peak as before.

## Metric

| Item | Baseline (MEASURED 2026-12-30) | Target |
|---|---|---|
| Expected memory of a RESHER `mix compile`, 95th percentile | 6212 MB | 5178 MB |
| Expected memory of `mix gatehouse.openspec.task`, median | 543 MB | 121 MB |
| Finished lanes left for later over an hour with nobody told | not counted | 0 |
