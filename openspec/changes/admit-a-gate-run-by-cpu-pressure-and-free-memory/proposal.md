## Why

`lagrange-lane-gate` admits a run by `nproc` and the load average. `read_load` takes the cores from `nproc` and the
one- and five-minute load from `/proc/loadavg`
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:892`); a precommit is refused when the
cores less the one-minute load are under the floor, a prepush or a step when the five-minute load is at or over 1.5
times the cores (`refusal`, same file, line 905 onwards; the floor message is on line 941). On a virtual check host
both inputs are wrong:
- `nproc` counts vCPUs the hypervisor steals;
- the load average counts tasks in uninterruptible sleep, which on a host in swap are tasks waiting on swap-in, not
  tasks that want a core.

The owner moved the check host 178 to 64 vCPUs on 2026-11-27 and asked (translated): "Rebalance the settings for it and
plan how we can load it fully and constantly." A load rule cannot load a host fully when it reads 0 idle cores while a
sixth of the CPU is idle. Linux already measures what admission needs: `/proc/pressure/cpu` says how long runnable
tasks waited for a core, and `MemAvailable` in `/proc/meminfo` says how much memory a new run can take without swap.

## Evidence

- MEASURED 2026-11-27 10:10Z on 178 (64 vCPU KVM, Intel Xeon Skylake, 64 GB), by the orchestrator, read only: a
  ten-second `/proc/stat` sample at a one-minute load of 134 had 34% steal, 36% user and system, 16% idle and 13%
  iowait from swap; `/proc/pressure/cpu` `some avg60` was 23.8. The floor rule (idle = `nproc` less the one-minute load)
  read 0 idle cores while 16% of the CPU was idle.
- MEASURED 2026-11-27 by the orchestrator from `/sys/fs/cgroup` on 178: one RESHER precommit unit peaked at 20.6 GB,
  other precommit units at 1.2 to 4.6 GB, a RESHER prepush at 4.5 GB. A rule that admits by cores alone admits the
  20.6 GB run beside four others on a 64 GB host; the same morning 7.8 GB sat in swap (see
  `size-the-run-slices-by-the-hosts-role`).
- What exists, approved and not built (0 ticked tasks each):
  - `deployment/FR-538` (`count-a-hosts-effective-cores-in-its-load-rules`) replaces `nproc` by `nproc` times one less
    the stolen share; it keeps the load average as the measure of demand, so iowait from swap still counts as demand.
  - `testing/FR-1571` (`admit-check-host-gate-runs-by-their-measured-cost`) admits a run when the CPU cost of the runs
    the host holds fits the effective cores; it weighs no memory.
  - Neither reads CPU pressure or free memory.

## What Changes

- **`deployment/FR-1586`: admission by CPU pressure and free memory.** When `/proc/pressure/cpu` is readable, a light
  run (precommit, precommit-step) is admitted while `some avg60` is under `LANE_GATE_CPU_PRESSURE` and `MemAvailable`
  less the growth still due of the admitted runs leaves the run's expected peak plus a reserve. A heavy run (prepush,
  step) uses the same rule with its own, heavier, expected peak. The expected peak is the largest of the last five
  recorded peaks of that repository and gate (`record-each-gate-runs-memory-peak-and-cpu-seconds`), else
  `LANE_GATE_PEAK_MB_LIGHT` or `LANE_GATE_PEAK_MB_HEAVY`. The idle-core floor and the load ceiling apply only when
  the pressure file cannot be read. The seat count, the one seat kept for light runs and `testing/FR-1571` still apply.
- **`deployment/FR-1587`: the host role sets the bounds.** New `loop_host` variables render the pressure bound, the
  two fallback peaks and the reserve into every lane-gate env file.

## Non-Goals

- The derivation of these values from the host's facts: `derive-a-hosts-gate-settings-from-its-facts`.
- The heavy queue's own admission in `Gatehouse.HeavyRun.Seat` (`packages/gatehouse/lib/gatehouse/heavy_run/seat.ex`);
  a later change may move it to the same signal.
- Editing `deployment/FR-538` or `testing/FR-1571`. At approval a person decides whether FR-538's load rule stays as
  the fallback this draft names (design D3).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-1586` and `deployment/FR-1587`.

## Metric

- Share of the CPU idle on 178 while a lane-gate run waits on the host (`lane-gate: ... the host is busy`): under 5%
  (16% at the 2026-11-27 10:10Z refusal).
- Swap in use on 178 at the end of a day of gate waves: under 1 GB (7.8 GB on 2026-11-27 10:15Z).

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`: `read_load`, `refusal`.
- `packages/lagrange_host/priv/ansible/roles/loop_host/templates/lane-gate.env.j2` and
  `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml`: four variables.
- Tests in `packages/lagrange_host/test/`. Package `lagrange_host`. No app, resource or new module.
