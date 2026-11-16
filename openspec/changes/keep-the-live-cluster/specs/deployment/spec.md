## ADDED Requirements

### Requirement: `deployment/FR-371` - a package change drops only the empty default cluster it made

When a PostgreSQL package install changes the packages, the `databases` role
SHALL drop the default cluster `main` of the pinned major only when all of
these hold: the cluster was not there before the install task ran, no row of
`lagrange_db_clusters` is named `main`, and its data directory holds no
database beyond `postgres`, `template0` and `template1` and no tablespace.
A default cluster that was there before the install, or that a row names,
SHALL be kept with a notice. A cluster the install made that holds a
database, or whose databases cannot be read, SHALL fail the play with a
message naming it, and SHALL NOT be dropped.

#### Scenario: a minor bump keeps the live cluster named main {#deployment/FR-371/S1}
- **GIVEN** a host whose cluster `18/main` holds the loop and staging databases and existed before the run
- **WHEN** a converge moves the PostgreSQL packages from one minor version to the next
- **THEN** `pg_dropcluster` is not run, `18/main` keeps its databases, and the play names the kept cluster in a notice

#### Scenario: the empty default cluster the install made is dropped {#deployment/FR-371/S2}
- **GIVEN** no `main` cluster before the install, no row named `main`, and an install that creates `main` with only the three databases
- **WHEN** the converge runs
- **THEN** `pg_dropcluster --stop <major> main` runs once

#### Scenario: a named main is kept {#deployment/FR-371/S3}
- **GIVEN** a row of `lagrange_db_clusters` named `main` and an install that creates `main`
- **WHEN** the converge runs
- **THEN** `pg_dropcluster` is not run

#### Scenario: a cluster that holds data or cannot be read is refused, not dropped {#deployment/FR-371/S4}
- **GIVEN** an install that creates `main`, and `main` holds a fourth database, or its data directory cannot be read
- **WHEN** the converge runs
- **THEN** the play fails with a message saying the cluster is not dropped, and `pg_dropcluster` is not run

### Requirement: `deployment/FR-372` - a major change upgrades the cluster of the same name

When a cluster of an older major with the same name as a row of
`lagrange_db_clusters` holds databases, and the pinned major has no cluster of
that name or an empty one, the role SHALL run `pg_upgradecluster -m upgrade`
from the older cluster before it would create one, after dropping the empty
pinned-major cluster. It SHALL then read back that every database directory
of the old cluster is present in the new one, and fail naming the missing
ones and the commands that serve from the old cluster again. The old cluster
SHALL be kept on disk with `start.conf` set to `manual`. When both majors hold
databases, nothing SHALL be upgraded or dropped, and on the loop port the play
SHALL fail naming the cluster.

#### Scenario: the older major is upgraded, read back and kept {#deployment/FR-372/S1}
- **GIVEN** `17/platform` holding a database and no `18/platform`, with the pin at 18
- **WHEN** the converge runs
- **THEN** `pg_upgradecluster -v 18 -m upgrade 17 platform` runs, `18/platform` holds the database, and `17/platform` has `start.conf` set to `manual`; an older cluster holding only the three databases is not upgraded

#### Scenario: an empty pinned-major cluster is replaced by the upgrade {#deployment/FR-372/S2}
- **GIVEN** `17/main` holding databases and an empty `18/main` the package made
- **WHEN** the converge runs
- **THEN** `18/main` is dropped and then the upgrade from `17/main` runs

#### Scenario: when both majors hold data nothing moves {#deployment/FR-372/S3}
- **GIVEN** `17/main` and `18/main` both holding databases
- **WHEN** the converge runs
- **THEN** neither `pg_dropcluster` nor `pg_upgradecluster` runs, and on the loop port the play fails naming `18/main`

#### Scenario: an upgrade that loses a database fails naming it {#deployment/FR-372/S4}
- **GIVEN** an upgrade after which a database directory of the old cluster is missing from the new one
- **WHEN** the read-back runs
- **THEN** the play fails naming the directory and the command that starts the old cluster again

### Requirement: `deployment/FR-373` - every running cluster is dumped before a package change

Before any PostgreSQL server, client or vector package changes version or is
first installed, the role SHALL dump each running cluster whole with
`pg_dumpall` to a gzipped file named by the UTC time, the major and the
cluster name, under a directory only root can enter, and SHALL keep the
newest `lagrange_pg_dump_keep` (3) of each cluster. A cluster that is down
SHALL be named and skipped. A dump that fails SHALL fail the play before the
package task and leave no partial file. With no package change, nothing SHALL
be dumped.

#### Scenario: a package change dumps each running cluster first {#deployment/FR-373/S1}
- **GIVEN** two running clusters and one stopped, and a package version that differs from the pin or is not installed
- **WHEN** the converge runs
- **THEN** each running cluster has a dump in a `0700` directory with a `0600` file before the install task runs, and the stopped one is named

#### Scenario: no package change, no dump {#deployment/FR-373/S2}
- **GIVEN** every PostgreSQL package at its pinned version
- **WHEN** the converge runs
- **THEN** no dump is written

#### Scenario: the newest three dumps are kept {#deployment/FR-373/S3}
- **GIVEN** a cluster with four earlier dumps
- **WHEN** a new dump is written
- **THEN** the newest three dumps of that cluster remain and the others of the cluster are removed

#### Scenario: a failed dump stops the change {#deployment/FR-373/S4}
- **GIVEN** a cluster whose `pg_dumpall` fails
- **WHEN** the converge runs
- **THEN** the play fails before the install task and no partial dump file remains

### Requirement: `deployment/FR-374` - the loop host dumps its cluster daily and proves each dump restores

On a host with `lagrange_db_loop`, the role SHALL install a persistent daily
systemd timer that dumps each running cluster the way `deployment/FR-373`
does, keeping the newest `lagrange_pg_dump_daily_keep` (7) of each, and
restores each new dump into a scratch server on a private socket. The run
SHALL pass only when the restored server holds the same databases with the
same count of user tables as the running cluster; otherwise it SHALL fail
naming both lists and keep the dump.

#### Scenario: the daily dump restores whole {#deployment/FR-374/S1}
- **GIVEN** a running `18/main` holding the loop and staging databases
- **WHEN** the daily run starts
- **THEN** it writes a dump, restores it into scratch, prints that the restore check passed for each database, keeps seven, and leaves no scratch directory

#### Scenario: a dump that restores short fails {#deployment/FR-374/S2}
- **GIVEN** a dump whose restore lacks a database or holds fewer tables than the cluster
- **WHEN** the daily run checks it
- **THEN** the run exits non-zero naming the restored and the live lists, and the dump is kept

#### Scenario: the loop host runs the check from a persistent timer {#deployment/FR-374/S3}
- **GIVEN** a host with `lagrange_db_loop`
- **WHEN** the converge runs
- **THEN** a timer with `Persistent=true` is enabled and its service runs the dump with `--check` keeping seven

### Requirement: `deployment/FR-375` - every converge sets the loop's turn limit

The `loop_host` role SHALL, on every converge after the owner's checkouts are
set up, set the loop's limit of turns at once to the sum of `turns` over the
rows of `lagrange_loop_claude_accounts` that define it, running
`mix lagrange.loop limits` as the owner in the first checkout. It SHALL read
the limit first and change nothing when it already equals the sum. With no
row defining `turns`, it SHALL leave the limit as it is. A limit that cannot
be read or set SHALL be named in a warning and SHALL NOT fail the converge.

#### Scenario: an empty loop database gets the sum back {#deployment/FR-375/S1}
- **GIVEN** accounts with `turns` 16 and 16 and a loop database with no limit set
- **WHEN** the converge runs, and then runs again
- **THEN** the limit is 32 after the first, the second reports no change, and a limit set by hand to another number is put back to 32

#### Scenario: no turns named, or a database out of reach {#deployment/FR-375/S2}
- **GIVEN** no account row defining `turns`, or a loop database the command cannot reach
- **WHEN** the converge runs
- **THEN** the limit is left as it is, or a warning names the account and the wanted limit and the converge goes on
