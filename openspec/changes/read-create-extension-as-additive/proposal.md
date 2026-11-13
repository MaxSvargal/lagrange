## Why

A generated application's extension migration runs
`execute "CREATE EXTENSION IF NOT EXISTS vector"`
(`sandbox/FR-247`). `Lagrange.Platform.MigrationClassifier` recognises one
raw statement, concurrent index creation, so every other `execute` reads
as unclassifiable. `mix lagrange.migrations.check` therefore refuses such a
migration (`deployment/FR-072`), and a publish withholds it. A RESHER lane
hit the refusal. The statement only adds, so refusing it costs the person
a blocked merge or a withheld migration and protects no data.

## What Changes

- The classifier reads an `execute` of a literal
  `CREATE EXTENSION IF NOT EXISTS <name>` as additive.
- `CREATE EXTENSION` without `IF NOT EXISTS`, and any statement holding
  `DROP`, stay unclassifiable.
- `mix lagrange.migrations.check` accepts the additive form; a publish
  applies it.

## Non-Goals

- Other raw SQL. Only this one statement form is recognised.
- Reading a down-migration or the extension's own install script.
- Narrowing the `DROP` refusal: an extension name containing `DROP` stays
  refused.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-072` adds three scenarios.

## Impact

- `lagrange_kernel`: `Lagrange.Platform.MigrationClassifier`.
- `lagrange_hosting` publish reads the same classifier and needs no edit.

## Consumers

- RESHER: `priv/repo/migrations/20261111120000_baseline.exs` creates
  `citext` with `CREATE EXTENSION IF NOT EXISTS`; such a migration passes
  the check and publishes.
- Axonn and Reelsberry: their next migration that creates an extension
  passes the same way.

Cost: none.
Escape hatch: none needed; only this one form changes.
