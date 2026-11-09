## Why

`mix prepush` on e29af1742 took 1663 s on the 16-core loop host (MEASURED 2026-11-08): `affected` 999 s, then `package_repeat` 138 s, `sobelow` 99 s, `ansible_lint` 90 s, `boundary.packages` 67 s, `gettext` 54 s and every other step under 12 s. The suites start only when every static step has finished, because `affected` needs all of them (`Ops.Gates.list(:prepush)`), and the static steps wait on each other in list order. Most of the static steps read nothing the suites write and write nothing the suites read, so the wait buys no safety.

## What Changes

- `affected` is marked as the step that runs the suites (`suites: true`) and needs `compile` and the four steps that write the build the lanes read: `packages compile alone`, `boundary.packages`, `gettext` and `ash_codegen`. `gettext` and `ash_codegen` leave the list-order chain so the suites do not wait behind the steps listed between them. Every other static step runs beside the suites.
- `package_repeat`, `test.quarantine` and `canary` keep their edges: they wait for all static steps and for `affected`, as today.
- A step may hold a lane slot and a machine seat while it runs (`Gatehouse.Step` field `slot`). The steps that start a build or a script and take no slot themselves (`packages compile alone`, `gettext`, `ash_codegen`, `shellcheck`, `ansible_lint`, `deps.audit`, `canary`) hold one, so a machine with one slot runs them in sequence with the lanes. `sobelow` and `boundary.packages` already take a slot per project.
- The gate table prints `affected`'s needs by name, and `mix gates.check` accepts a `suites` step's edges to static steps.
- The report, its step order, the exit code and `_build/prepush.passed` do not change.

## Non-Goals

- Running the static steps side by side with each other. The list-order chain stays; a gain there is its own measurement.
- Overlapping `package_repeat` with `affected`. It reruns the suites and `after: ["affected"]` stays.
- Changing the lane budget or the number of slots.
- A failing static step stopping the suites that run beside it. A run that fails a static step now finishes the suites before it reports.

## Impact

- `packages/gatehouse`: `Gatehouse.Step` (`slot`, `suites`), `Gatehouse.Gates.run/2`, `Gatehouse.Table`.
- `ops/lib/gates.ex`: the prepush list.
- Tests: `packages/gatehouse/test/gatehouse/gates_beside_test.exs`, `ops/test/gates/beside_suites_test.exs`, `ops/test/gates/static_independence_test.exs`.
- Expected gain: the 400 to 500 s the static chain takes before the suites start (UNMEASURED; task 4.1 measures it on the loop host).
