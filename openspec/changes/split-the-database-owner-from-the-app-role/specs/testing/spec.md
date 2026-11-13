## ADDED Requirements

### Requirement: `testing/FR-1254` - the kit decides which test databases a shared server holds are forgotten

For a named server and a product's database-name prefix, the test kit
SHALL give each database under the prefix one verdict: `keep` for the
current database, the database of a live worktree and its partitions;
`busy` for a database with open connections and no live worktree;
`orphan` for any other. A database outside the prefix SHALL get no
verdict. `mix lagrange.test.db` SHALL list the verdicts with connection
counts and change nothing; with `--prune` it SHALL drop the orphans
only, without forcing, and report each name.

#### Scenario: three verdicts {#testing/FR-1254/S1}
- **GIVEN** a server holding the prefix's current database, a live worktree's database with a partition, a database with a connection and no worktree, an unconnected database with no worktree, and `other_db`
- **WHEN** the plan is read
- **THEN** the first two and the partition are `keep`, the third `busy`, the fourth `orphan`, and `other_db` is absent

#### Scenario: prune drops orphans only {#testing/FR-1254/S2}
- **GIVEN** the server of S1
- **WHEN** `mix lagrange.test.db --prune` runs
- **THEN** only the fourth database is dropped and named, and every other database is still there

#### Scenario: a connection opened after the list {#testing/FR-1254/S3}
- **GIVEN** an orphan that gains a connection after the list and before the drop
- **WHEN** `--prune` drops it
- **THEN** the drop is refused, the database stays, the run reports it and exits non-zero

### Requirement: `testing/FR-1255` - the kit stops a run on a named server that lacks the connections it needs

Before any test on a named server, the kit SHALL compare the server's
free connections (`max_connections` minus the reserved connections minus
those in use) with the run's pool plus a margin, and when fewer are
free SHALL stop the run with the free, total, used, reserved and needed
numbers and the ways out, before the first test. `mix lagrange.test.db
--preflight` SHALL run only this check. The kit's own container SHALL
skip it.

#### Scenario: enough connections {#testing/FR-1255/S1}
- **GIVEN** a named server with 100 connections, 10 in use, 3 reserved, and a pool of 16 with a margin of 8
- **WHEN** the check runs
- **THEN** it passes and prints 87 free of 100 and 24 needed

#### Scenario: too few connections {#testing/FR-1255/S2}
- **GIVEN** the server of S1 with 80 in use
- **WHEN** a suite starts
- **THEN** the run ends before any test, the message holds 17 free of 100, 80 used, 3 reserved and 24 needed, and no test database was created

#### Scenario: the kit's own container {#testing/FR-1255/S3}
- **GIVEN** no server named
- **WHEN** a suite starts
- **THEN** the check does not run and the suite starts as before
