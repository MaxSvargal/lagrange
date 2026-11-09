## Context

- `Ops.Starter.check/2` generates the kernel starter into
  `tmp/starter`, runs `compile --warnings-as-errors` and more, and is
  called from `Ops.Gates.Runs.packages_compile_alone/0`.
- `mix lagrange_gen.new` and `mix lagrange_gen.gen.plan` produce a
  generated application from a plan; `LagrangeGen.Build.files/2` renders
  a plan's files without Igniter.
- `Gatehouse.Tests.Lanes` already reads `warning:` lines out of a
  `--warnings-as-errors` compile.

## Decisions

### D1. Generate with the generator's own tasks

`Ops.GeneratedApps.check/2` runs, for each fixture plan, `mix
lagrange_gen.new <name>` into `tmp/generated/<name>` against the
packages by path, copies the plan to `.lagrange/plan.json`, and runs
`mix lagrange_gen.gen.plan` and the items the plan names, as a person
would. Using the tasks, not `Build.files/2`, covers the Igniter
insertions too.

### D2. Only the generator's warnings count

The compile runs with `--warnings-as-errors`; on failure the check
reads the `warning:` lines and their file paths, keeps those under the
application's `lib/` and `test/`, and raises naming plan, file and line.
A warning only from `deps/` is printed and does not fail.

## Reuse record

- `Ops.Starter`: the env scrub and `mix!/3` runner, extracted to a shared
  helper rather than copied.
- `Gatehouse.Tests.Lanes` warning detection (`lanes.ex`, the
  `--warnings-as-errors` match).
- `mix lagrange_gen.new` and `gen.plan`.
- Considered and not used: compiling `Build.files/2` output with
  `Code.with_diagnostics/1` in the `lagrange_gen` suite. It misses the
  Igniter edits and the application's own config.

## Enforcement

- `platform/FR-233`: `ops/test/generated_apps_test.exs` for the warning
  filter over recorded compiler output, and the gate step itself for
  the five builds.

## Risks / Trade-offs

- [Gate time] five generated builds; Q2's measurement decides the tier.

## Migration Plan

Fixture plans, then the check with its filter, then the fixes the first
run asks for, then the gate call.

## Open Questions

None blocking. The proposal's Q2 carries its measurement.
