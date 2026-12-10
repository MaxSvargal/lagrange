## ADDED Requirements

### Requirement: `deployment/FR-2310` - an alter or constraint on a table the migration creates is additive

The migration classifier of `deployment/FR-072` SHALL read a `modify` inside `alter table(T)` and a `create constraint(T, ...)` as additive when `T` is created by a plain `create table`, with no `prefix`, earlier in the same forward body, as `deployment/FR-383` does for row level security. A non-concurrent `create index` or `create unique_index` SHALL stay additive on any table. The same `modify` or constraint on any other table, on a table made by `create_if_not_exists`, made after the operation, or named with a `prefix`, SHALL keep its category, and `remove` SHALL stay a drop on every table.

#### Scenario: a generated versions table with a later foreign key is additive {#deployment/FR-2310/S1}
- **GIVEN** a migration whose `up/0` or `change/0` creates `widgets_versions`, creates `widgets`, then runs `alter table(:widgets_versions) do modify :version_source_id, references(:widgets) end`, `create constraint` on `widgets_versions` and a `create index` on it
- **WHEN** it is classified
- **THEN** every operation is additive

#### Scenario: a modify on an existing table stays a narrowing {#deployment/FR-2310/S2}
- **GIVEN** the same `alter` and constraint on a table the migration did not create
- **WHEN** it is classified
- **THEN** the `modify` is `narrow_type` and the constraint is unclassifiable

#### Scenario: a table that was not created before does not count {#deployment/FR-2310/S3}
- **GIVEN** the `alter` ahead of the `create table`, after a `create_if_not_exists`, or naming a `prefix` the create did not
- **WHEN** it is classified
- **THEN** the `modify` is `narrow_type`

#### Scenario: remove on a created table is still a drop {#deployment/FR-2310/S4}
- **GIVEN** a migration that creates `widgets_versions` and then runs an `alter` holding `remove`, `modify` and `add`
- **WHEN** it is classified
- **THEN** the `remove` is a drop, and the `modify` and the `add` are additive
