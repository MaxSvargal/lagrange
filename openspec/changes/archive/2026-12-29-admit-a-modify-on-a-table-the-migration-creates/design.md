## Context

`Lagrange.Platform.MigrationClassifier.analyze/1` reads the forward body (`up/0`, else `change/0`) into entries and
runs one pass over them, in order, remembering the tables a plain `create table` made (`deployment/FR-383` uses it for
row level security). Inside an `alter` block each operation is categorised alone: `add` additive, `remove` drop,
`modify` narrow_type. `create constraint` is unclassifiable, since only table and index creates are recognised.

## Decisions

- **D1. Generalise the existing pass, not a second one.** `admit_row_level_security` becomes
  `admit_on_created_tables`: for each entry it asks whether it is an admitted operation on a table created by an earlier
  entry, then remembers what this entry created. Two walks would be two places to disagree about order.
- **D2. Admitted: `modify` in `alter table(T)` and `create constraint(T, ...)`.** Both change only a table no serving
  release reads. Index creation needs nothing: `create index` and `create unique_index` are additive on every table.
  A raw `CREATE INDEX` in `execute` is likewise already additive.
- **D3. `remove` stays a drop.** Dropping a column of a table created a line earlier is a no-op in effect, but no
  generator writes it, and a hand-written one is more likely a mistake than a need. Fail upward (the module's rule):
  a withheld drop is recorded as a debt a person sees; a missed one loses data.
- **D4. Only a plain `create table` counts.** `create_if_not_exists table` may find an existing table that a release
  reads; a create after the alter has not happened yet. A table with a `prefix:` option is remembered only when
  unprefixed, and an `alter`/`constraint` naming a `prefix:` never matches, so another schema's table of the same name is
  not taken for the created one. This also narrows `deployment/FR-383` for a prefixed create; no migration of RESHER or
  a platform product uses one.
- **D5. A mixed `alter` is categorised per operation.** `remove` in the same block stays a drop while `modify` and
  `add` are additive; a redactor cutting withheld operations still sees the container.

## Risks / Trade-offs

- [A modify on a created table read as additive when the name is reused in a later migration] -> the rule is per
  migration body, and a table created in a body does not exist before it runs.
- [A dynamic table name] -> `literal/1` fails and the operation keeps its category.

## Evidence

resher@213136ab4:priv/repo/migrations/20261210120941_add_service_tariffs.exs:1, 2026-12-10: `create table(:..._versions)`
with a plain `version_source_id`, then `create table(...)` for the source, then `alter table(...versions) do modify
:version_source_id, references(...)`; `mix lagrange.migrations.check` refused it as `narrow_type`.

## Forward review

### Related changes

- Extends `deployment/FR-383`; reads under `deployment/FR-072` and `deployment/FR-235`.

### Options

Two-way door: the rule is a pass over one body; removing it restores the old category.

### Load and time budget

One extra set lookup per entry; no measurable cost.

### Complexity

O(entries) per migration.

### Resource bounds

None: no process, no store.

### Recursion and re-entry

Pure function of the source.

### Failure and degraded mode

Anything the pass cannot read keeps its category; an unreadable table name admits nothing.

### Security and tenancy

n/a: classification only. The admitted forms cannot touch a table a release reads.

### Public interface

`classify/1` and `analyze/1` unchanged in shape; a `modify` or `create constraint` entry may now carry `:additive`.

### Observability

The deploy ledger records fewer withheld operations for generated migrations.

### Second and third step

Admit `remove` on a created table if a generator ever writes one.
