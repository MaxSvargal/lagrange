> Superseded 2026-11-18 by `run-lagrange-on-the-framework-preset`: the scaffold writes the preset that change owns. Returned to draft; no task was ticked.

## Why

`ship-a-product-gate-preset` gave gatehouse a `:product` preset of 14
precommit steps and 18 prepush steps, but none of the three places that
write a product's first gate configuration uses it:

- `packages/lagrange_gen/priv/base/.gatehouse.exs` lists 7 precommit
  steps by hand, and `verification/FR-066` pins that list.
- `mix lagrange_gen.install` writes a default `.gatehouse.exs` with 7
  steps by hand.
- `mix lagrange_kernel.install` adds the `precommit` and `prepush`
  aliases and writes no `.gatehouse.exs`, so the starter product of
  `platform/FR-065` runs gatehouse's four defaults.

A product generated today therefore misses `graph`, `tier`,
`source_rules`, `text`, `readonly`, `registries`, `test_integrity`,
`deprecations`, `doc_links` and `shellcheck` at precommit, and
`connection`, `sobelow` and `deps.audit` at prepush. It also runs the
whole-tree planner, not the preset's diff planner. Each new preset step
reaches such a product only by hand.

## What Changes

- All three writers produce a `.gatehouse.exs` that says
  `gates: [preset: :product]` and lists only the steps the preset lacks:
  `test_hygiene`, `restated deps` and `encapsulated libraries` for the
  `lagrange_gen` base, plus `usage_rules` for `lagrange_gen.install`
  (`verification/FR-066`, modified).
- A product just generated or installed passes its own `mix precommit`
  on the first run. A preset step that cannot pass on a fresh product is
  in `skip:` with its reason, and `mix gatehouse.brief --gates` lists it
  (`testing/FR-1185`).
- A `.gatehouse.exs` the product already has stays as it is, as today.

## Non-Goals

- Moving existing products (Axonn, Reelsberry, RESHER) to the preset.
  Axonn moves in `ship-a-product-gate-preset` task 7.1. The others move in
  their own repositories.
- A check that fails a product whose hand-written ladder lags the preset.
  Naming the preset is the fix: a product that names it gets each new
  preset step with its next gatehouse version.
- Changing what a preset step checks, or adding steps to the preset.
- The generator rewrite of `generate-a-product-that-boots-from-its-declaration`.
  That change writes the same preset later. This change only stops new
  products from starting behind until then.

## Capabilities

### New Capabilities

### Modified Capabilities
- `verification`: `FR-066`. A generated app's gates come from the
  product preset, not a hand-written list.
- `testing`: `FR-1185`. A freshly written product passes its own
  precommit, and each preset step it cannot pass is skipped with a reason.

## Impact

- `packages/lagrange_gen/priv/base/.gatehouse.exs` and the goldens under
  `packages/lagrange_gen/test/golden/` that print it.
- `packages/lagrange_gen/lib/mix/tasks/lagrange_gen.install.ex`
  (`@gatehouse_exs`).
- `packages/lagrange_kernel/lib/mix/tasks/lagrange_kernel.install.ex`
  writes `.gatehouse.exs` when the product has none.
- `ops/lib/starter.ex` also runs the starter product's `mix precommit`.
- No new dependency. The preset and its reader already exist
  (`Gatehouse.Preset`, `Gatehouse.Gates`).

Assumption: a skip with a reason is acceptable for a preset step that a
fresh product cannot pass, such as `connection` before
`port-the-products-to-the-standard-connection` lands. The other option
was to hold this change until then, which leaves every product generated
until then without the preset.
