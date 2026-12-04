## ADDED Requirements

### Requirement: `sandbox/FR-1569` - an environment owns a database that no sandbox claims

The platform SHALL create a database for an environment, named from the
environment's id and not from any sandbox's. Storage reconciliation
SHALL count a live environment as the claim of its database, so the
database is never an orphan while the environment exists. Deleting the
environment SHALL release its database to the same grace and retention
as a sandbox's.

#### Scenario: an environment gets a store with no sandbox {#sandbox/FR-1569/S1}
- **GIVEN** a production environment with no sandbox
- **WHEN** its store is provisioned
- **THEN** a database `env_<environment id>` exists and no sandbox record is created

#### Scenario: a live environment's store is not an orphan {#sandbox/FR-1569/S2}
- **GIVEN** the store of S1
- **WHEN** storage reconciliation runs past its grace period
- **THEN** the store is not listed as an orphan and is not dropped

#### Scenario: a deleted environment's store follows the grace period {#sandbox/FR-1569/S3}
- **GIVEN** the store of S1 and its environment deleted
- **WHEN** storage reconciliation runs before and after the grace period
- **THEN** it is reported before and reclaimable after, as a sandbox's store is

### Requirement: `sandbox/FR-1570` - only the migrator changes an environment's schema

An environment's database SHALL have a migrator role that owns it and
its tables and a row role that holds DML on every table and sequence,
present and future, and owns none. Migrations SHALL run as the migrator.
The application SHALL receive only the row role. The platform's own
role on the database SHALL have a statement timeout and a connection
limit.

#### Scenario: the row role reads and writes {#sandbox/FR-1570/S1}
- **GIVEN** an environment store migrated with a `posts` table
- **WHEN** the row role inserts and selects a post
- **THEN** both succeed

#### Scenario: a table created later is open to the row role {#sandbox/FR-1570/S2}
- **GIVEN** the store of S1
- **WHEN** a later migration creates `comments`
- **THEN** the row role can insert into `comments`

#### Scenario: the row role cannot change the schema {#sandbox/FR-1570/S3}
- **WHEN** the row role runs `CREATE TABLE x (id int)` or `DROP TABLE posts`
- **THEN** each is refused with insufficient privilege, and the schema is unchanged

### Requirement: `sandbox/FR-1571` - a pool to an environment's store opens on first use and closes when idle

The platform SHALL open a connection pool to an environment's database
on the first checkout and SHALL close it after a configured idle period
with no checkout.

#### Scenario: no pool before the first request {#sandbox/FR-1571/S1}
- **GIVEN** an environment store with no request yet
- **WHEN** the platform's connections to the cluster are counted
- **THEN** none is to that store, and after one checkout there is one pool

#### Scenario: an idle pool closes and a used one stays {#sandbox/FR-1571/S2}
- **GIVEN** two open pools, one checked out every 50 ms and one unused
- **WHEN** the idle period of 100 ms passes three times
- **THEN** the unused pool is closed and the used one is open
