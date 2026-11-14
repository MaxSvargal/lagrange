## ADDED Requirements

### Requirement: `deployment/FR-383` - row level security on a table the migration creates is additive

The migration classifier of `deployment/FR-072` SHALL read `ALTER TABLE t ENABLE ROW LEVEL SECURITY`, `ALTER TABLE t FORCE ROW LEVEL SECURITY` and `CREATE POLICY p ON t ...`, each a single literal `execute` statement, as additive when `t` is created by a plain `create table` earlier in the same migration body. The same statements on any other table, and every other row level security statement (`DISABLE`, `NO FORCE`, `DROP POLICY`, `ALTER POLICY`) or a string holding a second statement, SHALL stay unclassifiable.

#### Scenario: security on a table created in the same migration is additive {#deployment/FR-383/S1}
- **GIVEN** a migration whose `up/0` or `change/0` creates `widgets` and then enables and forces row level security on it and creates a policy
- **WHEN** it is classified
- **THEN** every operation is additive

#### Scenario: security on an existing table is not additive {#deployment/FR-383/S2}
- **GIVEN** the same statements on a table the migration did not create, ahead of its create, or after a `create_if_not_exists`
- **WHEN** it is classified
- **THEN** each of those statements is unclassifiable

#### Scenario: removing or relaxing security is not additive {#deployment/FR-383/S3}
- **GIVEN** a migration that creates `widgets` and then disables its security, drops or alters a policy, or runs a second statement in the same string
- **WHEN** it is classified
- **THEN** that statement is unclassifiable
