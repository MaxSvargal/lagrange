## Why

A check host's gate capacity is set by hand in its inventory. The `loop_host` role has fixed defaults for the knobs
that size it: `lagrange_loop_lane_gate_seats: 2`, `lagrange_loop_lane_gate_floor: 4` and `lagrange_loop_heavy_runs: 2`
(`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:143`, lines 145 and 158), rendered as
`LANE_GATE_SEATS`, `LANE_GATE_FLOOR` (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/lane-gate.env.j2:7`)
and `PREPUSH_HEAVY_RUNS`, which `lagrange-prepush` passes as `GATEHOUSE_HEAVY_RUNS`
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush:543`), and the slice ceilings (lines 172
to 177 of the defaults). Only `lagrange_loop_host_heavy_runs` reads a host fact, the memory, through `lagrange_total_mb`
(`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:161`, read at
`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/heavy_queue.yml:45`). So each hardware move needs a person to
measure and edit the inventory.

## Evidence

- The owner, 2026-11-27 (translated): "We moved server 178 to more powerful hardware, it has 64 cores now. Rebalance the
  settings for it and plan how we can load it fully and constantly." The move of 178 from 32 to 64 vCPUs needed a hand
  edit of seven knobs with measurements in the check host's inventory (`ops/ansible/inventory/group_vars/all/loop.yml`
  of the check host repository, not on this host), as the edits of 2026-11-21 to 11-23 did (commits fa54944, 346c278 and
  c4fc68e of that repository, named in that file's comments, per the orchestrator).
- MEASURED 2026-11-27 10:10Z on 178 by the orchestrator: 64 vCPUs, 64 GB, 34% steal in a ten-second `/proc/stat`
  sample. The steal is part of the host's facts; a rule on `nproc` alone over-counts by a third.
- What exists: `deployment/FR-439` and `coding-loop/FR-581` (`size-the-warm-slot-pool-from-the-host`, approved) size a
  loop host's warm-slot pool from its cores and memory and refuse a silent lower cap: the same pattern for loop slots,
  not for lane-gate seats or heavy runs. `deployment/FR-538` and `deployment/FR-539`
  (`count-a-hosts-effective-cores-in-its-load-rules`, approved, not built) take the effective cores as a variable,
  default 0 (measure at each claim), and derive nothing at converge. `deployment/FR-378`
  (`budget-host-resources-at-converge`, approved) refuses an inventory over the host's supply; it sizes nothing.

## What Changes

- **`deployment/FR-1591`: derived defaults.** At converge the role reads the vCPUs, `MemTotal` and a ten-second steal
  sample and, for each knob the inventory leaves unset, derives: the effective cores; the lane-gate seats per
  repository; the floor; the heavy runs; the slice ceilings by host kind (`deployment/FR-1588`). A knob the inventory
  sets is used as set.
- **`deployment/FR-1592`: `mix host.converge --check` names them.** The check run prints one line per knob with its
  value, `derived` or `set`, and the facts it came from.

## Non-Goals

- Admission at claim time: `admit-a-gate-run-by-cpu-pressure-and-free-memory`. Seats derived here are an upper
  bound that admission fills.
- Loop host warm slots (`deployment/FR-439`) and the converge budget (`deployment/FR-378`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-1591` and `deployment/FR-1592`.

## Metric

- Knobs of gate capacity set by hand in the check host inventory after its next converge with this change: 0 (seven on
  2026-11-27).

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml`: the knob defaults become empty (derive).
- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/`: a facts task (vCPUs, memory, steal) and the derivation,
  before `tasks/lane_gate.yml` and `tasks/heavy_queue.yml`.
- Tests in `packages/lagrange_host/test/`. Package `lagrange_host`. No app, resource or new module.
