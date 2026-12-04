## Why

`LagrangeApp.Probe` (`packages/lagrange_app/lib/lagrange_app/probe.ex`) is
one 1,956-line module with 6 public and 161 private functions (MEASURED
2026-11-24). It already marks nine responsibilities with section comments
(`packages/lagrange_app/lib/lagrange_app/probe.ex:223` navigation, `:356` operations, `:1058` submitting, `:1280`
the rows, `:1521` people, `:1644` reads, `:1698` roles, `:1771` plans,
`:1939` the rest), and the operations section alone is 702 lines
(`packages/lagrange_app/lib/lagrange_app/probe.ex:356-1057`). Three sections share hidden state through the process
dictionary under three keys (`:visitor` at `packages/lagrange_app/lib/lagrange_app/probe.ex:1163`, `:1166`, `:1530`,
`:1856`; `{__MODULE__, :owner}` at `:1531`, `:1584`; `{__MODULE__, :holder,
role}` at `:1892`, `:1901`), so a reader cannot see which section depends on
which.

The approved complexity change assumed the split had happened: its task 6.1
(`openspec/changes/fit-every-package-under-its-complexity-ceiling/tasks.md:63`)
is ticked on "a later change having split `LagrangeApp.Probe`", but only
`Probe.Form` (270 lines) and `Probe.Rule` (180 lines) were taken out, and
`packages/lagrange_app/complexity.ceiling` still allows two modules over 400
lines for the package. Three of the probe's eleven finding kinds (`empty`,
`link`, `not_covered`) are named by no test in `lagrange_app` or
`lagrange_gen`.

## What Changes

- The public interface stays exactly as it is: `LagrangeApp.Probe.command/0`,
  `main/0`, `plan/0`, `report/1`, `findings/2` and `required?/2`, with the
  same output lines. Generated operation tests keep calling `findings/2`
  (`packages/lagrange_gen/lib/lagrange_gen/operation_test.ex:19`).
- Each marked section becomes one internal module under `LagrangeApp.Probe.`:
  `Navigation`, `Operations`, `Submit`, `Rows`, `People`, `Reads`, `Roles`
  and `Plans`, each tagged `@moduledoc tier: :internal`.
- The process-dictionary state moves behind one internal module,
  `LagrangeApp.Probe.Visitor`, the only module that reads or writes those keys.
- The probe's internal state map becomes a struct, `%LagrangeApp.Probe.State{}`,
  and the public `plan` map gets a named type, `LagrangeApp.Probe.plan()`.
- Characterization tests are written first for the three finding kinds no
  test names.
- The two seam rows that name `probe.ex` (`ops/seams.exs:236`
  `read_then_filter`, `ops/seams.exs:320` `no_runtime_atoms`) move to the
  files that hold the code after the split.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. No requirement changes; `skip_specs: true`.

## Impact

- `packages/lagrange_app/lib/lagrange_app/probe.ex` and nine new files under
  `packages/lagrange_app/lib/lagrange_app/probe/`.
- `packages/lagrange_app/test/lagrange_app/`: three characterization tests.
- `ops/seams.exs`: two rows re-pointed.
- `packages/lagrange_app/complexity.ceiling`: `modules_over_400` falls from 2
  to 1 (only `wiring.ex`, 593 lines, stays over).
- Products and generated applications: none. The public functions, their
  output and `LagrangeApp.Probe.command/0` are unchanged.
