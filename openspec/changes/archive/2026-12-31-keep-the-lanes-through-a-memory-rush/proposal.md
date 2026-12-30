## Why

On 2026-12-30 at 06:10:22 MSK the kernel's OOM killer ended about 17 lanes of the check host in one second (64 GB of memory, load 288). A converge, every hourly timer and the lanes ran at the same time. The lanes carried a higher OOM score than the check runs, so they went first. No killed lane left a marker in its report, so nobody started one again.

- The hourly canary, the repack, the disk keeper and the sweep of `/tmp` all start at minute 00 (`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:371`), the minute of the nightly proof and the dependency check.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-self-converge:119` starts a play however little memory is free.
- The steward's lane pass (`packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex:53`) reads only what a lane wrote itself, and a killed lane writes nothing.

## What Changes

- **`deployment/FR-12291`**: the heavy timers of a loop host never start in the same minute, and a delay that keeps accounts apart is the same each time.
- **`deployment/FR-12292`**: a self converge waits, for a bounded time, while the host is short of free memory, and says so.
- **`deployment/FR-12293`**: the health probe lists the lanes whose unit a kill ended, with the time and systemd's own line.
- **`deployment/FR-12294`**: every lane unit of a loop account has the OOM score of a loop run, whoever starts it.
- **`coding-loop/FR-12441`**: the steward starts a killed lane again, once per kill and at most twice in six hours, then opens one item.

## Non-Goals

- Which slice systemd-oomd judges, the score of a loop run and the room a lane-gate claim needs: `end-one-run-on-a-memory-overrun` names them.
- The memory bound of a lane-gate claim: `admit-a-gate-run-by-cpu-pressure-and-free-memory` names it.
- A process that kills every unit of the account: `refuse-a-kill-of-every-process-to-a-check-run` names it.
- A higher memory limit anywhere.
- A lane that ended by itself without a marker: that is its own failure, and a person reads it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: ADDED `deployment/FR-12291`, `deployment/FR-12292`, `deployment/FR-12293`, `deployment/FR-12294`.
- `coding-loop`: ADDED `coding-loop/FR-12441`.

## Impact

- `lagrange_host`, `packages/lagrange_host/priv/ansible/roles/loop_host`: the schedules in the defaults, three timers, `lagrange-self-converge` and its unit, `lagrange-health-units`, a drop-in in `slices.yml`, the steward's unit.
- `lagrange_loop`, `packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex` and `crashes.ex`: the restart of a killed lane.

## Consumers

- Every host with the `loop_host` role.
  Cost: one read of the user manager's journal a minute; a converge may start up to 15 minutes later.
  Escape hatch: `lagrange_loop_self_converge_free_mb: 0` never waits; a host without `lane_reports` restarts nothing.

## Metric

| Item | Baseline (MEASURED 2026-12-30) | Target |
|---|---|---|
| Killed lanes of one OOM event that nobody started again | 17 | 0 |
| Heavy hourly timers that start in one minute | 4 | 1 |
