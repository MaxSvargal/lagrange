## Context

The loop store (`LAGRANGE_LOOP_DATABASE_URL`) is one database per host. Every product loop on the host writes it,
each from its own Lagrange pin, and any pin's `mix lagrange.loop setup` migrates it forward. A migration therefore
meets writers older than itself.

## Evidence

- `packages/lagrange_loop/priv/repo/migrations/20261219080951_require_a_bound_on_every_hold.exs:21`:
  `modify(:until, :utc_datetime_usec, null: false)` with no default.
- `packages/lagrange_loop/lib/lagrange/loop/store/hold.ex:70`: `attribute(:until, ..., allow_nil?: false)`, no
  default; an older pin's `place` omits the column, so only a database default keeps its insert valid.
- `mix ash_postgres.generate_migrations --dry-run` after `migration_defaults` printed one `modify(:until, ...,
  default: fragment("now() + interval '7 days'"))` and nothing else.
- Fault injection: with `20261219131032_default_a_holds_bound.exs` removed, the test names
  `{"20261219080951_require_a_bound_on_every_hold.exs", "holds", :until}`.

## Decisions

- **D1. The default is set the Ash way**, `migration_defaults` in the resource's `postgres` block, so the snapshot
  carries it and a later generation does not drop it. The value matches the backfill's `ELSE` branch and the hand
  fix on the host; on that host the generated `SET DEFAULT` is a no-op.
- **D2. The check is a store package test, not a gate step.** It reads only `packages/lagrange_loop/priv/repo/migrations`
  and runs with the package's tests; no new step or config.
- **D3. A later default clears an earlier NOT NULL.** That is the expand/contract repair, and it makes the fault
  injection (removing the default) red, which a per-file marker alone would not.
- **D4. The marker is a comment**, `# every pin writes: REASON`: a module attribute set and never read warns.
- **D5. Only the forward body (`up/0`, else `change/0`) and only `alter table`.** A new table has no older writer;
  `down/0` runs only on a rollback.

## Forward review

### Related changes

`admit-a-modify-on-a-table-the-migration-creates` (`deployment/FR-2310`) classifies product migrations for a deploy;
this change covers the shared loop store, which `lagrange.migrations.check` reads only for migrations new since a base.

### Options

Two-way door: the test can move into `lagrange.migrations.check` later without changing the rule.

### Load and time budget

Parses 19 small files once per test run, well under a second.

### Complexity

Linear in migration statements.

### Resource bounds

The migrations directory of one package.

### Recursion and re-entry

None.

### Failure and degraded mode

A migration that does not parse fails the test with the parse error.

### Security and tenancy

None: the loop's own schema files.

### Public interface

None: a test and a resource default.

### Observability

The failing assertion names the file, table and column.

### Second and third step

Read `execute` SQL that adds NOT NULL or a CHECK constraint; apply the rule to other shared stores if one appears.
