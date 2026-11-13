## MODIFIED Requirements

### Requirement: `deployment/FR-072` — migrations leave the schema usable by the release still serving

A platform migration SHALL be checked before it merges: a drop, a rename,
a narrowing type change, or an operation the check cannot read SHALL be
refused unless the migration is marked as a contraction. An `execute` of
a literal `CREATE EXTENSION IF NOT EXISTS <name>` SHALL read as additive,
and a publish SHALL apply it. Setup SHALL
apply migrations with a lock wait bounded to seconds, SHALL retry a
migration that could not get its lock, and SHALL bound each statement's
time. A migration that fails SHALL leave the serving release serving.

#### Scenario: a drop without the contraction mark is refused {#deployment/FR-072/S1}

- **WHEN** a change adds a platform migration that removes a column and is not marked as a contraction
- **THEN** the gate fails naming the migration and the operation
- **AND** the same migration marked as a contraction passes

#### Scenario: a migration waits on a lock without blocking traffic {#deployment/FR-072/S2}

- **GIVEN** a transaction holding a lock on a table a migration alters
- **WHEN** setup runs that migration
- **THEN** the migration gives up its lock wait within the bound and retries, reads and writes of that table keep succeeding meanwhile, and the migration applies once the lock is free

#### Scenario: a failed migration keeps the old release serving {#deployment/FR-072/S3}

- **WHEN** a migration fails during a deploy
- **THEN** the new release is not started, the serving release answers throughout, and the deploy reports the failing migration

#### Scenario: an extension created if absent passes the check {#deployment/FR-072/S4}

- **WHEN** a change adds a migration whose only operation is `execute "CREATE EXTENSION IF NOT EXISTS vector"`
- **THEN** the gate passes without a contraction mark

#### Scenario: an extension created without the guard is refused {#deployment/FR-072/S5}

- **WHEN** a change adds a migration whose only operation is `execute "CREATE EXTENSION vector"`
- **THEN** the gate fails naming the migration and the statement as unclassifiable

#### Scenario: a publish applies the guarded extension {#deployment/FR-072/S6}

- **WHEN** the classifier reads a migration whose only operation is `execute "CREATE EXTENSION IF NOT EXISTS vector"`
- **THEN** the operation is `:additive`, so a publish applies it and withholds nothing
