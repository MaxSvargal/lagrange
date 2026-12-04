## Why

The framework does not run the gate set it ships. Lagrange's gates are
`Ops.Gates`, a hand-written 942-line module (`ops/lib/gates.ex`), while
products get `Gatehouse.Preset` (`packages/gatehouse/lib/gatehouse/preset.ex:5-34`).
`Ops.Gates` redefines `compile`, `format` and `quarantine` (`:536-552`,
`:641-656`) instead of taking `Gatehouse.Steps.step/1`, keeps a
`@preset_skips` table of preset steps it runs under other names
(`:87-93`) that only the gate table reads, and hand-lists its OpenSpec
checks (`:241-402`), a list that differs from the extension's
`Gatehouse.OpenSpec.checks/0` (`packages/gatehouse_openspec/lib/gatehouse/open_spec.ex:161`):
Lagrange runs `Lessons`, `Citations` and `ForwardReview`, which products
never get, and products run `Freeze`, `DesignBytes` and `GraderRefs`,
which Lagrange's list lacks. The writers produce three more step sets:
`mix gatehouse.install` writes `Gatehouse.Steps.defaults(:precommit) ++
[:graph, :readonly]` (`packages/gatehouse/lib/mix/tasks/gatehouse.install.ex:82-85`),
and `lagrange_gen`'s base template and `mix lagrange_gen.install` each
write their own hand list (`packages/lagrange_gen/priv/base/.gatehouse.exs:2-20`,
`packages/lagrange_gen/lib/mix/tasks/lagrange_gen.install.ex:37`). A fix
in one set does not reach the others, and an agent moving between
repositories sees different names for the same check (gates review F1).

Skips and report-only levels are encoded four ways, none with an end
(gates review F18): a keyword `gates:` has `skip:` but a module gate
cannot use it (`packages/gatehouse/lib/gatehouse/gates.ex:818-836`);
Lagrange's skips sit in `@preset_skips`; `LAGRANGE_CANARY=0` skips from
the environment (`ops/lib/canary.ex:110-122`); and `prompt_names`
"reports, not blocks" inside its run function (`ops/lib/gates.ex:506-535`).

## What Changes

- **A framework preset (`testing/FR-1366`).** `preset: :framework` is the
  `:product` steps of each rung, less the steps it declares inapplicable
  with a reason, plus the checks of `Gatehouse.Pack.Framework` and of
  each module in `gates: [packs:]`. A pack check may replace a product
  step, with a reason the gate table prints; a pack check that reuses a
  preset step's id is refused.
- **One OpenSpec check list (`testing/FR-1367`).** Every preset's
  `openspec_check` steps are the extension's `checks/0` in its order,
  then the packs' OpenSpec checks. `checks/0` lists every OpenSpec check
  module the extension ships.
- **Every writer writes the product preset (`testing/FR-1368`).**
  `mix gatehouse.install`, `lagrange_gen`'s base template,
  `mix lagrange_gen.install` and `mix lagrange_kernel.install` write
  `gates: [preset: :product]` and no step list; the generator's own
  checks go in as a pack; a freshly written product passes its first
  `mix precommit`.
- **Skips and levels for every gate (`testing/FR-1369`).** The `skip:`
  and `level:` entries of `verification/FR-1317` apply under every
  preset and to a module gate; a run function never decides its level;
  an environment variable never skips a step.
- **Lagrange runs `gates: [preset: :framework, packs: [Ops.Gates.Pack]]`.**
  `Ops.Gates` shrinks to the pack of checks only Lagrange has.

Deleted: `@preset_skips`, the hand OpenSpec list of `Ops.Gates`, its
redefined `compile`, `format` and `quarantine`, the `gate` module
callbacks `Ops.Gates` implements, the three hand step lists the writers
emit, the `LAGRANGE_CANARY=0` switch and the report branch inside
`prompt_names`'s run function.

Supersedes: task 6.1 of `ship-a-product-gate-preset` (Lagrange on the
preset) and the whole of `write-the-product-preset-into-the-scaffold`
(`testing/FR-1185`, `verification/FR-066`); the orchestrator writes their
notes. It also takes the product-preset bullet of
`run-fewer-quieter-gates-within-a-budget`, whose tasks 4.1 and 4.2 keep
using `Gatehouse.Preset` as it stands.

## Non-Goals

- Changing what any check checks: the steps move, their logic does not.
- The rung declarations and their properties: `give-every-repository-one-gate-ladder-and-lane-worker`.
- The check metadata, the skip and level row shape and their expiry:
  `rebuild-the-gates-on-one-check-kernel` (`verification/FR-1315`,
  `verification/FR-1317`).
- Settings validation of `packs:`, `skip:` and `level:`: the section
  schema of `declare-gatehouse-settings-in-one-schema`.
- A product's move onto the preset: each product takes it through its
  own change; the canary reports until it does.
- Seats and admission: `admit-every-gate-run-through-one-seat`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1366` to `testing/FR-1369`, the capability
  `ship-a-product-gate-preset` used for `testing/FR-1132` to `FR-1137`.

## Impact

- `packages/gatehouse`: `Gatehouse.Preset` (`:framework`, `packs:`),
  a `Gatehouse.Pack` behaviour and `Gatehouse.Pack.Framework`,
  `Gatehouse.Gates.skips/1` and level reading for module gates,
  `mix gatehouse.install`.
- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.checks/0` gains
  `Lessons`, `Citations` and `ForwardReview` with their levels.
- `packages/lagrange_gen`: the base `.gatehouse.exs` and
  `mix lagrange_gen.install` write the preset and a pack of the
  generator's checks. `packages/lagrange_kernel`: `mix lagrange_kernel.install`.
- Lagrange: `.gatehouse.exs`, `ops/lib/gates.ex` becomes
  `ops/lib/gates/pack.ex`, `ops/lib/canary.ex`.

## Consumers

- Lagrange: `ops/lib/gates.ex` runs the hand catalogue the framework
  preset replaces.
- Axonn: `.gatehouse.exs` on `preset: :product` takes the same
  OpenSpec list and the same skip and level rules.

Cost: one preset clause, a `Gatehouse.Pack` behaviour with one callback,
one shipped pack module and the `packs:` key.
Escape hatch: a product keeps a keyword step list or a module gate;
`skip:` and `level:` work for both, so it drops a preset step without
forking the preset.

## Depends on

- `rebuild-the-gates-on-one-check-kernel`: a pack's checks are kernel
  checks with their own metadata, levels and derived commands; this
  change only composes them.
- `give-every-repository-one-gate-ladder-and-lane-worker`: the preset
  declares the four rungs and their properties; a preset step list is
  per rung.
