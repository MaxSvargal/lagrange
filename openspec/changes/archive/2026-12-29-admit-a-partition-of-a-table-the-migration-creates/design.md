## Context

`Lagrange.Platform.MigrationClassifier.analyze/1` reads the forward body into entries and runs one pass over them in order (`admit_on_created_tables/1`), remembering the tables a plain `create table` made. `deployment/FR-383` admits one row level security statement per `execute` on such a table; `deployment/FR-2310` admits `modify` and `create constraint`. A string with a `;` between statements is refused, and any string holding `DROP` is unclassifiable before the pass.

## Decisions

- **D1. The same pass, one more admission.** `partitions_on/2` reads an unclassifiable top-level `execute`; when it admits the string, the partitions it made join the created set, so a later `execute` securing a partition is admitted by `deployment/FR-383`. Two passes would be two places to disagree about order.
- **D2. A statement list, every statement recognised.** The string, with one `DO $$ BEGIN ... END $$` wrapper stripped, is split on `;`; each piece must match a recognised form, else the whole string stays unclassifiable. A `$` left in the body (a second dollar quote, `EXECUTE $q$...$q$`) refuses the string, so no nested SQL is read. A `;` inside a literal splits it into pieces that do not match, which fails upward.
- **D3. Forms.** `CREATE TABLE [IF NOT EXISTS] p PARTITION OF t` with `DEFAULT` or `FOR VALUES FROM | IN | WITH (...)`, `t` created; `ALTER TABLE [ONLY] t ATTACH PARTITION p` with such a bound, `t` and `p` created; `ALTER TABLE x ENABLE | FORCE ROW LEVEL SECURITY` and `CREATE POLICY ... ON x`, `x` created (the `deployment/FR-383` forms); `DROP POLICY IF EXISTS y ON p`, `p` a partition an earlier statement of the same string made. Names take the `deployment/FR-383` form: optional `public.`, optional quotes, lower-cased.
- **D4. At least one partition statement.** A list of row level security statements alone stays under the one-statement rule of `deployment/FR-383`, so this change admits nothing that rule refuses unless a partition is in it.
- **D5. `IF NOT EXISTS` on the partition is accepted.** The generator writes it so its release step can rerun the same statements. The parent is new in this body, so no table can already be its partition; the remaining case, an unrelated table already named `<parent>_y2020`, would make the following `DROP POLICY IF EXISTS` and policy statements act on that table. Accepted: such a name collision with a brand-new parent is not a shape any generator writes, and refusing the form would refuse every ledger migration.

## Risks / Trade-offs

- [An unrelated table already holding a partition's name] -> D5; the policy it gets is the restrictive one the same string creates.
- [A dynamic string] -> `literal/1` fails and the `execute` stays unclassifiable.

## Evidence

resher@0c7c574ab:priv/repo/migrations/20261213124457_add_stock_demand_ledger.exs:73, 2026-12-13: the partition block of the generated stock demand ledger, refused by `mix lagrange.migrations.check`; the fixture `packages/lagrange_kernel/test/fixtures/migrations/partitioned_ledger.exs` is that file with its module renamed.

## Forward review

### Related changes

- Extends `deployment/FR-383` and sits beside `deployment/FR-2310`; reads under `deployment/FR-072` and `deployment/FR-235`.

### Options

Two-way door: one admission in the created-tables pass; removing it restores the old category.

### Load and time budget

A few regex matches per statement of an `execute` string; no measurable cost.

### Complexity

O(statements) per migration.

### Resource bounds

None: no process, no store.

### Recursion and re-entry

None. The pass reads each entry once; a partition admitted in one `execute` joins the created set for the entries after it only.

### Failure and degraded mode

Any statement not recognised leaves the whole `execute` unclassifiable, as before: the migration is withheld and recorded, never applied unread.

### Security and tenancy

Row level security statements are admitted only on a created table, and `DROP POLICY IF EXISTS` only on a partition the same string made, so no existing table's policy is dropped or relaxed by an admitted string (D5 names the one collision left).

### Public interface

None new: `classify/1` and `analyze/1` answer `:additive` for more operations.

### Observability

`mix lagrange.migrations.check` and the deploy ledger list the operation as before, now as additive.

### Second and third step

Read a partition a product's release step adds to an existing table at runtime: out of a migration, so outside this classifier.
