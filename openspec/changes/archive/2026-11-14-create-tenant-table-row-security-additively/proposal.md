## Why

`mix lagrange.migrations.check` reads raw SQL as additive only for `CREATE INDEX`. A migration that creates a tenant table and then runs `ALTER TABLE ... ENABLE ROW LEVEL SECURITY`, `FORCE ROW LEVEL SECURITY` and `CREATE POLICY ...` on it is `unclassifiable`, and marking it `@contraction` would be a false label. RESHER change 177 (SCR-001) hit this, and every new tenant table does.

## What Changes

- `Lagrange.Platform.MigrationClassifier` reads `ENABLE ROW LEVEL SECURITY`, `FORCE ROW LEVEL SECURITY` and `CREATE POLICY` as additive when the target table is created by a plain `create table` earlier in the same migration body.
- The same statements on any other table stay `unclassifiable`. `DISABLE`, `NO FORCE`, `DROP POLICY`, `ALTER POLICY` and any multi-statement string stay non-additive.

## Non-Goals

- Any other raw SQL, and any other classification rule.

## Impact

- `packages/lagrange_kernel`: `lib/lagrange/platform_migration_classifier.ex`, `test/lagrange/platform/migration_classifier_row_level_security_test.exs`.
- Capability: `deployment`.

## Consumers

- Products with tenant tables: a migration that creates the table and secures it passes the check without a `@contraction` mark.
  Cost: none.
  Escape hatch: none needed; an existing table's change of access still fails the check.
