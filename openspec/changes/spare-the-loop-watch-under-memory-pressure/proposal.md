## Why

`deployment/FR-017` (`openspec/specs/host-hardening/spec.md:283`) says memory pressure kills the build or the sandbox,
never the platform. On a loop host the platform is the loop watch, `lagrange-loop-REPO.service` of the loop owner, and
the build is a lane-gate seat run in `lagrange-runs.slice`. No requirement says which of them systemd-oomd and the
kernel pick first, or that the lane gate holds a run back while memory is already pressed: `deployment/FR-1586` admits
by CPU pressure and `MemAvailable` only (`host_busy`,
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1557`), and `deployment/FR-349` caps the
run slice without a floor under the watch
(`packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-runs.slice.j2:5`). This change fills that gap
of `deployment/FR-017` for the loop host; see `## Evidence`.

## Evidence

- 2026-12-11 21:00 MSK, host 178: memory PSI `full avg60` 39%, swap 7 of 7 GB. systemd-oomd killed
  `lagrange-loop-resher.service` (6 restarts) and `lagrange-loop-lagrange.service`, both under the owner's
  `user@1000.service`, which carries `ManagedOOMMemoryPressure=auto`
  (`packages/lagrange_host/priv/ansible/roles/confinement/files/user-20-oomd.conf`), while 41 lane-gate seat BEAMs
  held 16 GB in `lagrange.slice/lagrange-runs.slice`.
- Read on 178 the same evening: `memory.min` is 0 on `user.slice`, `user-1000.slice`, `user@1000.service` and
  `app.slice`; the ceilings of `app.slice` (50%/60%), `heavy.slice` (35-45%) and `lagrange-runs.slice` (40%/45%) sum
  past physical memory, so global pressure is reached before any one cap.

## What Changes

- **`deployment/FR-2637`: the watch outlives the runs.** The `loop_host` role writes a drop-in for each watched
  row's loop unit with `ManagedOOMPreference=avoid` and `MemoryMin` of `lagrange_loop_watch_memory_min_pct` (2)
  percent of physical memory. The sum over the watched rows is the floor of `app.slice`, `user@UID.service`,
  `user-UID.slice` and `user.slice`, since a floor holds only as far as its ancestors' do; the play fails when the sum
  is not under `app.slice`'s `MemoryHigh`. `lagrange-runs.slice` and each seat run carry
  `ManagedOOMPreference=prefer`, a seat run also `OOMScoreAdjust=500`, so oomd and the kernel pick a seat run first.
- **`deployment/FR-2638`: no run starts into memory pressure.** `lagrange-lane-gate` refuses a claim, as "the host
  is busy" (exit 75, which `lagrange-lane-run --wait` and the land and main queues wait out), while
  `/proc/pressure/memory` `full avg10` is over `LANE_GATE_MEM_PRESSURE`, default 10, rendered from
  `lagrange_loop_lane_gate_mem_pressure`. A heavy claim with `--wait` waits in the heavy queue instead, bounded by
  `LANE_GATE_LOAD_WAIT_S`.

## Non-Goals

- No new ceilings for `app.slice`, `heavy.slice` or `lagrange-runs.slice`: their sizing per host role belongs to
  `size-the-run-slices-by-the-hosts-role`. A check host with no watched row gets no floor.
- No change to the product host's confinement budget of `deployment/FR-017`.

## Impact

- `packages/lagrange_host`: `lagrange-lane-gate`, `lane-gate.env.j2`, `lagrange-runs.slice.j2`,
  `app.slice-10-lagrange.conf.j2`, `slices.yml`, `repo.yml`, `checkouts.yml`, the role defaults, the shared test case
  and two new test files. Reaches 178 and the check hosts through their next converge; a watch restarts once on the
  converge that writes its drop-in.

## Consumers

- Every loop host: its watches survive a seat run's memory spike, and a run that would start into pressure waits.
  - Cost: a claim waits while `full avg10` is over 10; the watches hold 2% of memory each against reclaim.
  - Escape hatch: `lagrange_loop_lane_gate_mem_pressure: 100` turns the admission off in effect, and
    `lagrange_loop_watch_memory_min_pct: 0` writes no floor.
