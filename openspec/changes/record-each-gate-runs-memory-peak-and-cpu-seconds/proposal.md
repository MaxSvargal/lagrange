## Why

Seats, admission bounds and slice ceilings of a check host are set from what a gate run costs, but no run records its
cost. `lagrange-lane-gate` starts each run as a transient unit in `lagrange-runs.slice` with `--collect`
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1118`), so its cgroup and its
`memory.peak` and `cpu.stat` are gone when the unit ends; `cleanup` keeps only the run log as
`lane-gate-REPO-SEAT.last.log` (same file, line 694 onwards). The heavy queue starts its runs in `heavy.slice`
(`packages/gatehouse/lib/gatehouse/heavy_run/queue/runner.ex:53`) and `mix gatehouse.heavy status` prints each holder's
id, place, time and label (`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:612`), no memory or CPU.

## Evidence

- 2026-11-27 the orchestrator read the unit peaks on 178 by hand from `/sys/fs/cgroup` while the units ran: one RESHER
  precommit at 20.6 GB, other precommits at 1.2 to 4.6 GB, a RESHER prepush at 4.5 GB. Units that had ended were not
  readable.
- What exists: `testing/FR-1388` (`record-each-gate-steps-cpu-time`, built) records `cpu_s` per gate step inside the
  gate's BEAM, not per run unit and not memory; `testing/FR-1571` (approved, not built) needs each finished lane-gate
  run's `cpu_s` and `wall_s` and names no source for them; `verification/FR-905` (`judge-tests-by-work-not-host-speed`)
  holds each step's BEAM heap to a baseline. `size-local-gate-slots-by-measured-peak` dropped the `memory.peak` reading
  on the dev host because a gate there shares its group (its tasks.md, "Decision"); a lane-gate unit owns its group.
- The owner, 2026-11-27 (translated): "Rebalance the settings for it and plan how we can load it fully and constantly."

## What Changes

- **`testing/FR-1586`: each lane-gate run records its unit's cost.** At the end of every run the unit's shell reads its
  own cgroup's `memory.peak` and `cpu.stat` `usage_usec`; the entry samples `memory.current` and `memory.stat` `anon`
  while the run lives and keeps the anon of the highest sample. The run log's last line and one row of
  `LANE_GATE_LOGS/runs.tsv` carry repository, gate, tree, exit, peak, anon at the peak, CPU seconds and wall seconds.
  This row is the history `testing/FR-1571` and `deployment/FR-1586` read.
- **`testing/FR-1587`: `mix gatehouse.heavy status` prints the figures of running units.** Each holder line gains
  `mem CUR/PEAK MB, anon A MB, cpu S s` read from its unit's cgroup.

## Non-Goals

- Admission by these figures: `admit-a-gate-run-by-cpu-pressure-and-free-memory`, `testing/FR-1571`.
- Per-step memory: `verification/FR-905`.
- Recording on hosts without cgroup v2: the fields are left out there.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1586` and `testing/FR-1587`.

## Metric

- Share of finished lane-gate runs on 178 with a `runs.tsv` row holding a peak: 100% (0 today).

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`: the unit's shell, the watchdog's
  sampler, `cleanup`.
- `packages/gatehouse/lib/gatehouse/heavy_run/queue.ex`: `status/0` holder lines.
- Tests in `packages/lagrange_host/test/` and `packages/gatehouse/test/gatehouse/`. Packages `lagrange_host` and
  `gatehouse`. No app, resource or new module.
