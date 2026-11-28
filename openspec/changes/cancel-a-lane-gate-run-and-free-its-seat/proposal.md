## Why

`lagrange-lane-gate` on the check host 178 has no way to end a run that a
person or an agent has decided to drop. On 2026-11-22 a run unit was stopped
by hand with `systemctl --user stop`. Two things were left behind:

- The unit's heavy run. The run was `mix gatehouse.heavy -- mix prepush`
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:739`),
  and its ticket in the heavy queue stayed, so it kept holding a heavy seat
  and its VM kept working.
- The seat's unit. The seat's lock, its holder and the unit
  `lagrange-lane-gate-REPO-N` were not removed in step. The next run on that
  seat then went red with `Unit already loaded`, because `systemd-run
  --unit=` (`lagrange-lane-gate:746`) refuses a name that is still loaded.

Today the only ends are the run's own: its exit, its wall time
(`deployment/FR-448`), a gone client (`deployment/FR-446`) and the
orphan sweep. The approved `queue-a-detached-lane-gate-run-instead-of-refusing-it`
adds `cancel ID` (`deployment/FR-534`), but it is addressed by a run id, so
it reaches only a detached run; an attached run has no id and a person at
the host knows a seat, not an id. Its one sentence for a running run says
"stop it as the wall time does", and it names neither the heavy run nor a
unit left loaded.

A search of the open drafts and approved changes (grep `cancel`, `lane-gate`,
`orphan`, `already loaded`) found no change that covers a seat-addressed
cancel, the heavy run of a stopped seat, or a loaded unit with no holder. The
nearest are `deployment/FR-534` and `deployment/FR-446`, cited here and not
modified.

## What Changes

- **`cancel` ends a run by seat or by id.**
  `lagrange-lane-gate REPO cancel seat N` and `cancel ID` stop the run on a
  seat, its heavy run and its seat unit, restore the clone and free the seat
  (new requirement, deployment namespace). For an id of a running detached
  run it is the "stop as the wall time does" of `deployment/FR-534`, made
  complete; a queued id stays with `deployment/FR-534`.
- **A claim clears a unit left loaded.** Before a seat's unit is started, a
  unit of that name with no live holder is stopped, reset and waited out, so
  a run never fails with `Unit already loaded`.
- **A seat freed without its run is not free for the heavy queue.** A heavy
  run whose directory is a freed seat's clone, and whose process is gone, is
  cancelled by the claim that frees the seat, as `mix gatehouse.heavy cancel`
  does.

## Non-Goals

- Cancelling a queued run: `deployment/FR-534`.
- Why the hand stop of the unit was needed that day. Nothing here changes the
  wall time, the orphan time or the heavy queue's own hang check.
- A cancel from the Mac over `lagrange-prepush`: `lagrange-prepush --cancel`
  keeps its own rules.
- Ending a stray VM outside every unit: `deployment/FR-535`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds three requirements (ids in specs/deployment/spec.md).

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`:
  the `cancel` subcommand and the claim's unit clearing.
- `packages/lagrange_host/test/loop_host_lane_gate_cancel_test.exs`, new.
- No resource, migration or role-variable change.

## Consumers

- Lagrange lanes and the orchestrator, who stop a run on dev1 or 178 by hand
  today. Cost: none; a new subcommand. Escape hatch: not calling it.
- RESHER lanes on the same hosts: same behaviour once it names the host.

## Metric

- Runs that fail with `Unit already loaded` in a lane gate run's `entry.log`
  on the check host: baseline 1 seen on 2026-11-22 (read from the entry logs
  before the change lands), target 0.
- Hand `systemctl --user stop` of a lane-gate unit: target 0, `cancel` instead.
