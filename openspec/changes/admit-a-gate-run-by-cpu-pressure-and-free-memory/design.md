## Context

`read_load` and `refusal` in
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:892` decide a lane-gate claim from
`nproc` and `/proc/loadavg`. The run then starts in `lagrange-runs.slice` through `systemd-run`
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1118`). The test hooks
`LAGRANGE_LANE_GATE_LOADAVG` (line 894) and `LAGRANGE_LANE_GATE_STAT` (`deployment/FR-538`) already let a test name the
files read; this change adds `LAGRANGE_LANE_GATE_PRESSURE` and `LAGRANGE_LANE_GATE_MEMINFO`.

## Decisions

### D1. CPU pressure stands for demand

`some avg60` of `/proc/pressure/cpu` is the share of the last minute in which at least one runnable task waited for a
core. It does not count tasks waiting on I/O or swap, and a stolen core shows as waiting, so it needs no steal sample.
A run is admitted while it is under `LANE_GATE_CPU_PRESSURE` (default 20). avg60, not avg10, so one burst of a
compile does not flip admission; not avg300, so a wave that ended frees the host within about a minute.

### D2. Memory: the expected peak against what is free

`free = MemAvailable - sum over admitted running runs of max(0, expected_peak - memory.current of its unit)`.
A run is admitted when `free >= expected_peak(run) + LANE_GATE_MEM_RESERVE_MB` (default 4096). The expected peak is
the largest `memory_peak_mb` of the last five finished runs of the same repository and gate from the records of
`record-each-gate-runs-memory-peak-and-cpu-seconds`, else `LANE_GATE_PEAK_MB_LIGHT` (default 6144) for precommit and
precommit-step, `LANE_GATE_PEAK_MB_HEAVY` (default 8192) for prepush and step. The largest, not the median: the
2026-11-27 RESHER precommit of 20.6 GB beside runs of 1.2 to 4.6 GB is the case that pushes a host into swap.

### D3. The load rule is the fallback

When the pressure file is missing or unreadable (an older kernel, a container), the floor and ceiling of the base,
with the effective cores of `deployment/FR-538` once built, decide as before. The memory check of D2 still applies
when `/proc/meminfo` is readable. A person decides at approval whether FR-538 keeps this fallback role.

### D4. The refusal line

`cpu pressure P at or over the bound B (some avg60); the host is busy` or
`MemAvailable A MB less G MB still due to admitted runs leaves F MB, under the peak K MB of REPO GATE plus the reserve R MB; the host is busy`.
Both exit 75 and start nothing, as the base refusals do; a run that waits in the heavy queue on the load
(`deployment/FR-560`) waits on the same reasons.

## Risks

- Five recorded peaks of a repository whose suite grew are low for a while; the reserve covers a part of it and
  `MemoryHigh` of the slice the rest.
- `memory.current` of a unit that already passed its peak counts as no growth due; the next claim may then over-admit
  until that unit ends. Accepted: units free their memory as they end.
