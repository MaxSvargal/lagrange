## ADDED Requirements

### Requirement: `testing/FR-1607` - a partition that failed its database setup on a transient error is rerun once

The lane runner SHALL rerun a test partition once when the partition ended red before its first test ran, its log
names SQLSTATE 40P01 (deadlock_detected), 40001 (serialization_failure) or 55P03 (lock_not_available), and no other
partition of the run failed a test. It SHALL print the first red as a harness fault with the SQLSTATE, then the
rerun's outcome; a green rerun SHALL count as green and a red rerun SHALL be the partition's red. It SHALL NOT rerun a
partition in which a test ran, a partition with any other error, or any partition when another partition failed a
test.

#### Scenario: a setup deadlock is rerun and passes {#testing/FR-1607/S1}
- **GIVEN** a partition whose log holds `ERROR 40P01 (deadlock_detected)` and no test line, and all other partitions green
- **WHEN** the lane runner ends the run
- **THEN** the partition is rerun once, the output holds `harness fault 40P01` for it, and the run is green when the rerun is green

#### Scenario: a failed test or another partition forbids the rerun {#testing/FR-1607/S2}
- **GIVEN** a partition that failed with 40P01 after a test ran, or another partition with a failed test
- **WHEN** the lane runner ends the run
- **THEN** the partition is not rerun and stays red

#### Scenario: another error or a second deadlock stays red {#testing/FR-1607/S3}
- **GIVEN** a partition that failed before its first test with a SQLSTATE outside the three, or whose rerun fails with 40P01 again
- **WHEN** the lane runner ends the run
- **THEN** the first case is not rerun, the second is rerun once only, and both end red naming the SQLSTATE

### Requirement: `testing/FR-1608` - test database setup holds a server-wide advisory lock around cluster-wide catalog writes

The kit's test database setup SHALL hold one `pg_advisory_lock` on the maintenance database of the server, with one
fixed key, around every statement that writes a cluster-wide catalog: role creation and alteration, `CREATE DATABASE`
(also of a clone) and `GRANT` or `REVOKE` on a database. The lock SHALL be released when the step ends, also on a
failure, and SHALL NOT be held while a template is being migrated beyond the existing template lock.

#### Scenario: concurrent setups on one server do not deadlock {#testing/FR-1608/S1}
- **GIVEN** one server and 8 setups started together, each cloning a template and upserting the same roles
- **WHEN** all setups run
- **THEN** every one ends without SQLSTATE 40P01 and each holds its own database

#### Scenario: the lock is released on a failure {#testing/FR-1608/S2}
- **GIVEN** a setup whose `CREATE DATABASE` fails
- **WHEN** it ends
- **THEN** the next setup on the server takes the lock without waiting
