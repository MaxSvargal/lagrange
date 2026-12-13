## ADDED Requirements

### Requirement: `deployment/FR-9341` - a partition of a table the migration creates is additive

The migration classifier of `deployment/FR-072` SHALL read a single literal `execute` string, bare or wrapped in one `DO $$ BEGIN ... END $$` block, as additive when it holds at least one partition statement and every statement in it is one of: `CREATE TABLE [IF NOT EXISTS] p PARTITION OF t` with a `DEFAULT` or `FOR VALUES` bound, where `t` is a created table; `ALTER TABLE [ONLY] t ATTACH PARTITION p` with such a bound, where `t` and `p` are both created tables; a row level security statement that `deployment/FR-383` admits, on a created table; or `DROP POLICY IF EXISTS x ON p`, where an earlier statement of the same string made `p` a partition. A created table is one a plain `create table` with no `prefix` made earlier in the same forward body, or a partition an earlier admitted statement made. The one-statement rule of `deployment/FR-383` SHALL hold for every other string. A partition statement on any other table, a string holding any other statement, control flow or a second dollar quote, and a string with no partition statement SHALL stay unclassifiable.

#### Scenario: a partition of a table created in the same migration is additive {#deployment/FR-9341/S1}
- **GIVEN** a migration whose `up/0` or `change/0` creates `moves` and then runs `CREATE TABLE ... PARTITION OF moves` with a `DEFAULT`, `FOR VALUES FROM ... TO`, `FOR VALUES IN` or `FOR VALUES WITH` bound, bare or in a `DO $$` block with `DROP POLICY IF EXISTS`, `ENABLE`, `FORCE` and `CREATE POLICY` on the new partition
- **WHEN** it is classified
- **THEN** every operation is additive

#### Scenario: a generated partitioned ledger migration is additive throughout {#deployment/FR-9341/S2}
- **GIVEN** the `up/0` a ledger generator writes: `create table` with `PARTITION BY RANGE`, its indexes, one `DO $$` block creating a default and yearly partitions each with its row policy, and row level security on the parent
- **WHEN** it is classified
- **THEN** no operation is withheld

#### Scenario: a partition made earlier counts as created {#deployment/FR-9341/S3}
- **GIVEN** a migration that creates `moves` and a partition of it, then enables row level security on the partition in a later `execute`, or that creates `moves` and `moves_old` and attaches `moves_old` to `moves`
- **WHEN** it is classified
- **THEN** every operation is additive

#### Scenario: a partition of an existing table is not additive {#deployment/FR-9341/S4}
- **GIVEN** the same partition statements on a table the migration did not create, ahead of its create, or after a `create_if_not_exists`, or an `ATTACH PARTITION` of a table the migration did not create or onto one it did not create
- **WHEN** it is classified
- **THEN** each of those statements is unclassifiable

#### Scenario: anything else in the string is not additive {#deployment/FR-9341/S5}
- **GIVEN** a string, bare or in a `DO $$` block, that creates a partition of a created table and also drops a table, drops a policy on a table it did not make a partition or without `IF EXISTS`, disables security, detaches a partition, secures a table the migration did not create, holds control flow or a second dollar quote, or a string of row level security statements with no partition
- **WHEN** it is classified
- **THEN** that statement is unclassifiable
