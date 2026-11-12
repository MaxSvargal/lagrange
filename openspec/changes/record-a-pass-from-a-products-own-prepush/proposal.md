## Why

RESHER's `mix.exs` defines a `prepush` alias of about 30 steps. Running
`mix prepush` there runs every step and writes nothing to
`_build/prepush.passed`: only `mix gatehouse.run prepush` records a pass
(`Gatehouse.Gates.record_commit/3`, `gates.ex:666-675`; the ledger path is
`gates.ex:704`). The `pre-push` hook then asks `mix gatehouse.passed prepush
<head>` (`priv/githooks/pre-push:31-32`), finds no row and refuses with
"prepush has no recorded pass ... run `mix prepush`"
(`gatehouse.passed.ex:20-23`). The operator, who just ran `mix prepush`,
runs the whole gate again.

A remedy exists. `mix gatehouse.passed.record GATE`
(`testing/FR-1191`) records a pass, and its moduledoc says a product whose
`prepush` is an alias ends the alias with it. RESHER's alias does not, and
nothing tells the operator: the refusal names `mix prepush`, the very command
that was run, and no check reads the product's aliases.

## What Changes

- **The refusal names the line** (`testing/FR-1226`). When
  `mix gatehouse.passed GATE COMMIT` finds no pass and the project's
  `mix.exs` defines an alias named `GATE` whose last step is not
  `gatehouse.passed.record GATE` (nor a `gatehouse.run GATE` step), the
  message says so, names the `mix.exs` line of the alias and the step to
  append.
- **The platform wraps the alias** (`testing/FR-1227`).
  `Gatehouse.GateAlias.wrap/2` takes a gate name and the alias steps and
  returns them with `gatehouse.passed.record GATE` appended, so a product
  writes `prepush: Gatehouse.GateAlias.wrap(:prepush, [...])` and a green
  run, and only a green run, records its pass.
- **The setup warns** (`testing/FR-1228`). `mix gatehouse.githooks` and
  `mix gatehouse.install` print the same finding for an unwrapped alias
  named like a gate, so it is met before the first refused push.

## Non-Goals

- Recording a pass from a run that did not finish green, or from a dirty
  tree (`testing/FR-1191` keeps that).
- Running a product's alias steps through the gate's ledger or planner.
- Editing RESHER's `mix.exs`; its owner applies the named line.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1226` to `testing/FR-1228`.

## Impact

`packages/gatehouse`: `Mix.Tasks.Gatehouse.Passed` (the message), a new
`Gatehouse.GateAlias` (reads `Mix.Project.config()[:aliases]` and the line
of `mix.exs`; `wrap/2`), `Mix.Tasks.Gatehouse.Githooks` and
`Mix.Tasks.Gatehouse.Install` (the warning). Ids from `mix
gatehouse.openspec.id_next testing`.

## Consumers

- RESHER (its `mix.exs` `prepush` alias): a green `mix prepush` stops being lost; one line in `mix.exs`.
  Cost: one extra step at the end of the alias, about 50 ms.
  Escape hatch: leave the alias unwrapped and run `mix gatehouse.run
  prepush`.
- Reelsberry, Axonn: the same if they alias a gate.
  Cost: as for RESHER.
  Escape hatch: as for RESHER.

## Evidence

- 2026-11-12, RESHER: a green 30-step `mix prepush`, a refused push, the
  gate run again.
- `gates.ex:666-675` and `:704` (the ledger written only through the
  gatehouse), `gatehouse.passed.ex:18-26` (the message),
  `priv/githooks/pre-push:31-32` (the hook).
- `testing/FR-1191` and `gatehouse.passed.record.ex` (the existing record
  step) and `testing/FR-940` (the read).
