## Why

The `loop_host` role gives every host the same slice ceilings:
`lagrange_loop_runs_memory_high: "40%"` and `lagrange_loop_runs_memory_max: "45%"` for `lagrange-runs.slice`, and
`lagrange_loop_work_memory_high: "50%"` and `lagrange_loop_work_memory_max: "60%"` for `app.slice`
(`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:172`, lines 172 to 177;
templates `packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-runs.slice.j2` and
`packages/lagrange_host/priv/ansible/roles/loop_host/templates/app.slice-10-lagrange.conf.j2`). The runs slice sits
below `app.slice` so that memory pressure ends a run, never a loop's watch (`deployment/FR-349`, the comment above
line 176). A check host (fleet role `:check`, `packages/lagrange_host/lib/lagrange_host/fleet.ex:11`) runs no loop and
no watch: its work is the lane-gate runs in `lagrange-runs.slice`
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1118`). There the loop host's split
throttles the gates while most of the memory stays unused.

## Evidence

- MEASURED 2026-11-27 10:15Z on 178 (64 GB), by the orchestrator, read only: `lagrange-runs.slice` stood at its
  `MemoryHigh` of 40% (26.1 GiB) with 6722 `high` events in `memory.events` and 7.8 GB in swap, while 30 GB was free
  and `app.slice` held 344 MB.
- The orchestrator then set 65% and 75% for the runs slice by hand in the check host's inventory
  (`ops/ansible/inventory/group_vars/all/loop.yml` of the check host repository, not on this host); this change makes
  that the role's rule, so the next check host needs no hand edit.
- The fleet's derived map gives a host its forwards, peers and seats but not its own role
  (`packages/lagrange_host/lib/lagrange_host/fleet.ex:155`), so the role cannot tell a check host today.

## What Changes

- **`deployment/FR-1588`: slice ceilings by host kind.** The fleet's derived map carries the host's own `role`. The
  `loop_host` role takes `lagrange_loop_host_kind` (`loop` or `check`, default the fleet role, else `loop`) and picks
  the default ceilings from it: on `loop` the values of today; on `check` `lagrange-runs.slice` 65% high and 75% max and
  `app.slice` 10% high and 15% max. A ceiling the inventory sets still wins.

## Non-Goals

- `heavy.slice` and `prepush.slice` ceilings (`deployment/FR-294`, `testing/FR-1239`).
- Ceilings derived from measured peaks: `derive-a-hosts-gate-settings-from-its-facts`.
- Converging 178. The orchestrator's hand values stay until a person converges with this change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-1588`.

## Metric

- `memory.events` `high` of `lagrange-runs.slice` on 178 per day: under 100 (6722 by 2026-11-27 10:15Z).

## Impact

- `packages/lagrange_host/lib/lagrange_host/fleet.ex`: `role` in `derive/2`.
- `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml`: `lagrange_loop_host_kind` and the four
  ceiling defaults.
- Tests in `packages/lagrange_host/test/`. Package `lagrange_host`. No app, resource or new module.
