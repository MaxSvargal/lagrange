## Why

The lane gate sizes its load rules from `nproc`. Its prepush ceiling is
`LANE_GATE_LOAD_PER_CPU` times `nproc`, and a precommit's idle cores are
`nproc` minus the one-minute load
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:616`,
`:620`, `:621`). On a virtual host whose hypervisor takes part of the CPU,
`nproc` counts vCPUs the host does not get. The check host has 32 vCPUs.
Under load only about 15 to 17 of them do work, so a ceiling of 48 admits
about three times the work the host can run. Tests that wait on a timer
then fail as timeouts.

The host role has no variable for `LANE_GATE_LOAD_PER_CPU`. On 2026-11-22
the check host's inventory set it through a repository row's `env:`, which
the lane gate's env file sources. It also raised the idle-core floor from 4
to 19 to stand in for the stolen cores. Both are workarounds:
- The row env also passes the variable into every run's unit.
- The floor of 19 prints "19 idle cores" for what are 4 effective ones.
- Neither follows the steal as it changes over the day.

The heavy seat's ceiling has the same gap. It is the load per CPU times
`Gatehouse.HeavyRun.Seat.cpus/0`, the machine's CPUs
(`packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:44`, `:150`). The
measurements are under `## Evidence`.

## Evidence

MEASURED 2026-11-22 10:30 MSK on the check host, read only: a five-second
`/proc/stat` sample had 40% steal, 34% user and system and 26% idle, at a
load of 42 on 32 vCPUs. The hourly steal from `sar` was:
- 0.1% of all time on an idle host on 2026-11-20;
- 22% to 35% of all time from 00:00 to 10:00 MSK on 2026-11-22, about half
  of the busy time.

At the same moment the dev host had 1.7% steal, as the orchestrator
reported.

MEASURED 2026-11-22 on the check host, read only:
- No file, process or pid limit was reached: LimitNOFILE 1048576, TasksMax
  87954, `pid_max` 4194304, no OOM kill.
- The prepush of lane gate run 20261122T045443Z-621203 started its first
  run at a five-minute load of 163.42, against the ceiling of 48.
- Its rerun started at a load of 9.49 with `--max-cases 45`, ran 4259 s
  and failed about 50 tests on 60 s timeouts.

MEASURED 2026-11-22 on the check host, from the lane gate run directories
and the `prepush-*.exit` files of the last 3 days: of 27 red prepushes, 9
(33%) had at least one timeout among their failing tests.

MEASURED 2026-11-22 on the check host (figures from the operator's brief; the
route log `route-land.log` is not on this host): with
`lagrange_loop_lane_gate_floor: 19` idle cores of 32 set by hand for the
stolen CPU, the lane gate refused with exit 75 at a load of 13 to 22
("18 idle cores of 32, below the floor of 19"). Runs then fell back to `dev1`,
which read load 88 to 116 on 16 cores at 14:00Z. The hand-set floor counts
cores that follow neither the steal as it changes nor the load: at 18 idle
of 32 the host refused work it could run. The route half of this
defect, where a refused run goes, is the draft
`compare-both-seats-load-per-core-before-a-refused-gate-falls-back`.

## What Changes

- **`deployment/FR-538`: the lane gate's load rules count the host's
  effective cores.**
  - The cores are `LANE_GATE_LOAD_CORES` when it is set over 0.
  - Otherwise they are `nproc` times the share of the wanted CPU time that
    `/proc/stat` shows the host was not stolen, over a short sample. A host
    with no steal column, or an idle sample, counts all of `nproc`.
  - The prepush ceiling, the precommit's idle cores and each refusal line
    use those cores, and the line names the vCPUs and the stolen share.
- **`deployment/FR-539`: the host role sets the load per CPU and the
  effective cores.**
  - `lagrange_loop_load_per_cpu` (default 1.5) is rendered into every
    lane-gate env file as `LANE_GATE_LOAD_PER_CPU`, and into the prepush
    env as `GATEHOUSE_LOAD_PER_CPU`.
  - `lagrange_loop_effective_cores` (default 0, measure) is rendered as
    `LANE_GATE_LOAD_CORES`. When it is over 0, it is also rendered into the
    prepush env as `GATEHOUSE_SEAT_CPUS`.
  - A value that is not a positive number, or 0 for the cores, fails the
    play.

Already covered, cited and not specified again:

| Concern | Covered by |
|---|---|
| The prepush ceiling and the five-minute load | `deployment/FR-449` |
| A heavy seat's ceiling, the load per CPU times its CPUs | `testing/FR-1348` |
| `GATEHOUSE_SEAT_CPUS` overrides a seat's CPUs | `Gatehouse.HeavyRun.Seat.cpus/0` |
| The coding loop's load bound net of steal | `coding-loop/FR-523` |
| The lane gate's core budget and its weights | `admit-check-host-runs-by-a-core-budget` |

## Non-Goals

- Measuring steal inside `Gatehouse.HeavyRun.Seat`. Its ceiling is read
  once at start (`testing/FR-1348/S2`), when an idle host shows no steal.
  A host with steal sets `lagrange_loop_effective_cores`.
- Changing the core budget of `admit-check-host-runs-by-a-core-budget`.
  Its weights are cores of CPU time, which steal does not count, and a host
  sets its cores explicitly.
- Buying, resizing or moving a host. That is the owner's call.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: FR-538 and FR-539 are added.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`:
  the effective cores, the steal sample and the refusal lines.
- `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml`,
  `templates/lane-gate.env.j2` and the prepush env template: the two
  variables and their checks.
- The check host's inventory drops the row-env `LANE_GATE_LOAD_PER_CPU`,
  sets `lagrange_loop_load_per_cpu` and puts the floor back to 4 once this
  lands.
- No resource or migration changes.

## Metric

- The share of prepush reds on the check host with at least one timeout
  among their failing tests, over 3 days of lane gate run logs: baseline 9
  of 27 (33%), target under 10%.
- The highest five-minute load at which the check host admitted a prepush,
  over the same window: baseline 163.42 on 32 vCPUs, target at most 1.5
  times the effective cores the entry logged.
