## Why

A declarative product should get most of its behaviour from declarations:
Ash resources, flows and screens. Hand-written code and tests should grow
slower than the number of declarations. No gate measures this.
`Gatehouse.Complexity` counts long modules and functions per package
(`packages/gatehouse/lib/gatehouse/complexity.ex:2`). It does not relate
code size to what is declared.

Measured on 2026-11-04:

- RESHER has 37 files that `use Resher.Resource` or `use Ash.Resource` in
  `lib`, 47,146 `lib` lines and 83,113 test lines. That is 1,274 code lines
  and 2,246 test lines per declaration. Its LiveViews alone are 15,000 of
  its 24,000 web lines.
- axonn already runs the complexity step over `apps/*`
  (`axonn .gatehouse.exs:70`, `apps/axonn/complexity.ceiling`), so a new
  row reaches it with no new setup.

Depends on: none.

## What Changes

- `Gatehouse.Complexity` gains two rows, `lines_per_declaration` and
  `test_lines_per_declaration`. These are the package's `lib` lines and
  `test` lines divided by its declaration count, rounded down.
- A declaration is a `lib` module that `use`s a module listed in
  `complexity: [declarations: [...]]`. Each module counts once.
- The rows behave like every complexity row. They are reported over the
  ceiling and never block, and `--write` only lowers them.
- With no `declarations:` setting, or with zero declarations, neither row
  is written.

## Non-Goals

- A failing gate (`testing/FR-059`).
- Weighting declarations by size. A resource with 30 attributes counts the
  same as one with 3.
- Counting the framework's packages. Lagrange sets no `declarations:`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1015` (lines per declaration are ratcheted)
  and `testing/FR-1016` (what counts as a declaration).

## Impact

- `packages/gatehouse`: two rows in `Gatehouse.Complexity` and one setting.
- Products: a product that sets `declarations:` gets two new rows on its
  next `mix gatehouse.complexity --write`.

## Consumers

- RESHER: `mix.exs` `precommit`, once it runs on Lagrange, with
  `declarations: [Resher.Resource, Ash.Resource]`.
- axonn: `apps/axonn/complexity.ceiling` gains the two rows, with
  `declarations: [Ash.Resource, Lagrange.Engine.Flow]`.

Cost: two rows in an existing step. Escape hatch: without `declarations:`,
nothing changes.
