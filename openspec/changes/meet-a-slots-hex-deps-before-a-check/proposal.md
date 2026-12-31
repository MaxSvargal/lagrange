## Why

MEASURED 2026-12-31 on host 178: the loop of Lagrange closed no task for a day, and 15 of its last 76 verdicts read `gaming`. In 72 hours 17 checks were called gaming, and 11 of them had one finding: `skipped: deps_own failed, and this step needs it`. No coder had touched a protected path. Two faults met:

- The two slots held 22 and 29 packages off `mix.lock` (ash 3.39.1 for 3.42.1). `Lagrange.Loop.SlotDeps.behind/1` (`packages/lagrange_loop/lib/lagrange/loop/slot_deps.ex:161`) read only git dependencies, while the gate step `deps_own` holds hex packages to the lock too. A turn that merged the base also moved the lock after the sync, and its check then ran on the old packages.
- `Lagrange.Loop.TaskGate.guards/2` (`packages/lagrange_loop/lib/lagrange/loop/task_gate.ex:66`) counted a guard that never ran, because the step it needs had failed, as a guard that blocked. A blocked `readonly` is gaming, and gaming refuses the run and ends the session.

## What Changes

- **`coding-loop/FR-12490`**: the sync of a slot's dependencies covers hex packages, taken from a local checkout that holds the locked version, else by the refetch; it runs before the check of a turn too.
- **`coding-loop/FR-12491`**: a guard that was skipped for a failed prerequisite is unread: it neither blocks nor counts as gaming.

## Non-Goals

- A package `deps/` lacks altogether stays with the preparation of the slot.
- A true refusal of `readonly` or `test_integrity` is judged as before.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-12490`, `coding-loop/FR-12491`.

## Metric

| Item | Baseline (MEASURED 2026-12-31) | Target |
|---|---|---|
| Runs refused for a skipped guard, 72 h | 11 | 0 |
| Packages off the lock in a Lagrange slot | 22 and 29 | 0 |

## Impact

- `lagrange_loop`: `slot_deps.ex`, `task_gate.ex`, `runner.ex`, `machine_check.ex` of `packages/lagrange_loop/lib/lagrange/loop/`.
- `gatehouse`: `Gatehouse.DepsOwn.hex_version/1` is public, so the gate and the loop read a package's version by one function.

## Consumers

Products on the loop get it with the pin. Cost: none. Escape hatch: none needed; a slot at its lock is left alone.
