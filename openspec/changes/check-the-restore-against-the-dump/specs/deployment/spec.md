## ADDED Requirements

### Requirement: `deployment/FR-598` - the restore check compares with what the dump held

The restore check of `deployment/FR-374` SHALL read the running cluster's
inventory (each database with its user table count) before and after the dump
and SHALL expect in the restored server every database that the dump connects
to and whose line is the same in both readings, each with that table count. A
database created, dropped or changed while the dump runs, or dropped after it,
SHALL NOT decide the verdict. An expected database missing from the restore or
holding fewer tables SHALL fail the run naming it and keep the dump.

#### Scenario: a database dropped during the dump does not fail the check {#deployment/FR-598/S1}
- **GIVEN** a running cluster from which one database is dropped while the dump runs, so the dump and its restore still hold it
- **WHEN** the daily run checks the restore
- **THEN** the check passes and counts the databases the dump held

#### Scenario: a table lost in the restore still fails {#deployment/FR-598/S2}
- **GIVEN** a restore in which a dumped database holds one table fewer than the cluster did during the dump
- **WHEN** the daily run checks the restore
- **THEN** the run exits non-zero naming that database and the dump is kept
