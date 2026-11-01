## Why

Setup stops at a guarded contraction when the data it guards on has not moved.
Axonn's change `pair-contractions-with-moves` decided the pairing belongs in
the contraction's own source, and its gate already accepts a contraction that
names `@moves`, but `Lagrange.Platform.Migrations.migrate_moving/4` still takes
a function and calls it once, before the first pending contraction. Until setup
reads the attribute, a guarded contraction the gate passes still raises at
setup.

## What Changes

- `migrate_moving/3` stops before each pending `@contraction`, in version order,
  and calls `report/0` of each module that contraction's `@moves [...]` names.
- `Lagrange.Platform.Release.migrate/0` loses its `moves` argument. **BREAKING**
  for `migrate/1`; axonn is its one caller and re-pins with this.
- `DropOldEngineColumns` names `Lagrange.Engine.RunFactsMove`.
- `deployment/FR-089` and `deployment/FR-090` come across from axonn's change.
- The migrations paragraph in `docs/agents/conventions.md` says so.

## Non-Goals

- `migrations.check` and `engine/FR-475/S4`: axonn holds both and has shipped them.
- A `Move` behaviour: `report/0` stays a convention, as axonn's design records.
- A product-level moves list: it pairs a move with a product, not a contraction.

## Capabilities

### Modified Capabilities

- `deployment`: setup runs the moves a pending contraction names.
