## Context

The classifier answers `:additive` only for forms it positively recognises (`deployment/FR-072`). Row level security on a table no serving release reads yet changes nobody's access; on an existing table it changes who may read live rows.

## Decisions

### D1. Created by a plain `create table`, earlier, in the same body

The classifier walks the body once in order and remembers each table a `create table` made. `create_if_not_exists` does not count, because the table may already exist. A statement ahead of the create does not count. Table names compare case-insensitively after removing quotes and a `public.` prefix.

### D2. One statement, positively matched

Only `ALTER TABLE t ENABLE|FORCE ROW LEVEL SECURITY` and `CREATE POLICY name ON t ...` match, as a single statement. A `;` followed by more text, `DISABLE`, `NO FORCE`, `DROP POLICY` and `ALTER POLICY` do not match, so they fail upward as before.

## Enforcement

- `deployment/FR-383/S1` to `S3`: `packages/lagrange_kernel/test/lagrange/platform/migration_classifier_row_level_security_test.exs`, table-driven over `up/0` and `change/0`.
