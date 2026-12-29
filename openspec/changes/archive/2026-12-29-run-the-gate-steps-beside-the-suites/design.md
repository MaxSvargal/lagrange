## Context

`Gatehouse.Gates.run/2` already starts every step once the steps it `needs` and the step listed before it (`after`) have finished, and runs ready steps side by side. `Ops.Gates.list(:prepush)` made the suites wait for every static step with `needs: checked`, and its static steps are a chain in list order, so the suites started after the sum of the static steps.

## Decisions

D1. The suites step carries `suites: true` and `needs: [compile | build writers]`; no runner change is needed to overlap. The writers are the steps that write a package's `_build/test` or the starter's build, which the lanes compile and test in: `packages compile alone`, `boundary.packages` (`--no-protocol-consolidation`), `gettext` and `ash_codegen`. Alternative: keep `needs: checked` and drop the chain, which still waits for the slowest static step. Rejected.

D2. `gettext` and `ash_codegen` take `after: []` and need `compile`, so the suites do not wait for the steps listed between them and the end of the chain. Every other static step stays in the chain.

D3. `suites: true` exempts a step from the FR-939 edge check, because it is the one step allowed to need some static steps and not others. The gate table shows its needs by name instead of `all above`.

D4. `Gatehouse.Step.slot` names a budget kind. `Gatehouse.Gates` takes `Gatehouse.Tests.Lanes.with_slot/3` (the run's lane slots, sized by the budget) and then `Gatehouse.HeavyRun.slot/2` (the machine's seats, `GATEHOUSE_MACHINE_SLOTS`) before a held step starts its clock, the order a lane takes them in, so a held step and a lane cannot wait on each other. A step that takes slots itself (`sobelow`, `boundary.packages` through `side_by_side/3`) is not held, since a nested take would wait on its own slot. Steps that run in the gate's own VM and take under 12 s (MEASURED 2026-11-08) are not held.

D5. `canary` is held as well: it already started beside the static chain and now starts beside the lanes.

## Edges that stay

| Step | Waits for | Reason |
|---|---|---|
| `affected` | `compile`, `packages compile alone`, `boundary.packages`, `gettext`, `ash_codegen` | they write the package builds its lanes compile and test in |
| `package_repeat` | every static step, and `affected` | it reruns the suites; a static failure ends it before it starts |
| `test.quarantine` | every static step, and both test steps | it reads the suites' outcome |
| `canary` | `compile`, `package_surface` | unchanged |

## Principle XI reuse record

Candidates: `Gatehouse.Gates.run/2` (reused unchanged for the overlap), `Gatehouse.Tests.Lanes.with_slot/3` and `Gatehouse.HeavyRun.slot/2` (reused for the held steps), `Gatehouse.Tests.Lanes.side_by_side/3` (what `boundary.packages` and `sobelow` already take). Nothing new is extracted.

## Risks

A static failure now shows after the suites end, up to 999 s later; `precommit` is unchanged and catches it first. On a machine whose lanes hold every slot a held step waits until a lane ends; the run is then no slower than before.

## Measurements

Pending: task 4.1.
