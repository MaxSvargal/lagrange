## Context

The lane gate decides claims in `refusal` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:905`)
and starts runs in `lagrange-runs.slice` (line 1118). The heavy queue runs in `heavy.slice`
(`packages/gatehouse/lib/gatehouse/heavy_run/queue/runner.ex:53`). systemd's `systemctl --user freeze UNIT` stops every
task of a unit's cgroup through `cgroup.freeze` and `thaw` resumes it; memory stays held.

## Decisions

### D1. One slice, one job at a time

`lagrange-filler.slice` with `CPUWeight=10`, `IOWeight=10`, `MemoryHigh=lagrange_loop_filler_memory_high` (default
25%) and `MemoryMax=lagrange_loop_filler_memory_max` (default 30%). At weight 10 against the gate slices' 100 the filler
gets about a tenth of a contended CPU and all of an idle one. One job at a time keeps its memory below the ceiling and
its preemption simple.

### D2. Order

`lagrange-filler` runs every 5 minutes (`lagrange-filler.timer`) and starts the first of:
1. a warm build of FR-552 for a repository whose `main` moved since its last fill (cheap, makes every next gate faster);
2. the whole proof of the draft's FR-1530 for a `main` without a whole verdict; the nightly one first;
3. `mix gatehouse.flake FILES --repeat 5` over the test files changed on `main` in the last 24 hours, at most once per
   file and tree, so `flake` events (`testing/FR-1083`) exist before a train meets the flake.
It starts nothing while a filler unit runs, while `some avg60` is at or over `LANE_GATE_CPU_PRESSURE`, while
`MemAvailable` is under `LANE_GATE_PEAK_MB_HEAVY` plus the reserve, or while a claim waited in the last
`lagrange_loop_filler_calm_s` (default 300).

### D3. Preemption

Before `refusal` returns a host reason (pressure, memory or the load fallback) for a claim, the lane gate runs
`systemctl --user freeze lagrange-filler.slice` (pressure) or `systemctl --user stop` of the filler's unit (memory),
writes `$LANE_GATE_LOGS/filler.waited` with the time, waits up to 10 s and judges again. Only a claim still refused
then exits 75 or queues. The filler thaws its slice on its next tick when `filler.waited` is older than the calm time.
A stopped job is due again in the next order.

Rejected: Nice alone. A niced build still holds memory a gate needs, and at 64 vCPUs with steal its CPU share is not
small enough to leave a waiting gate its cores.

## Risks

- A frozen whole proof holds its memory; with memory short the gate stops it, losing its progress. Accepted: a stopped
  proof is rerun from its cache.
- The filler competes with the heavy queue at night; the nightly proof is itself a filler job, so it no longer competes.
