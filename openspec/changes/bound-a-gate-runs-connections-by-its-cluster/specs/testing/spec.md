## ADDED Requirements

### Requirement: `testing/FR-1525` - a gate run holds no more database connections than its allowance

A gate run SHALL read its database connection allowance from the lane table's `db_connections/0`, else from `GATEHOUSE_DB_CONNECTIONS` when that is a positive integer, else take none. Given an allowance, the run's plan SHALL count 2 connections for each test case, and its lane pool, pinned or not, SHALL admit a lane only while the cases of the lanes held and of that lane stay within the allowance over 2. A lane that waits for that room SHALL be reported as `held there by DB connections`. A run without an allowance SHALL behave as it did.

#### Scenario: 31 lanes of a pool of 10 do not start together on an allowance of 90 {#testing/FR-1525/S1}
- **GIVEN** `GATEHOUSE_DB_CONNECTIONS` of 90, a table with no `db_connections/0`, 32 slots, 31 lanes that each ask for 10 cases and idle cores for all of them
- **WHEN** the lanes are admitted
- **THEN** the cases held at once never pass 45, at least one lane waits and starts only as a held lane ends, all 31 lanes finish, and the report says `held there by DB connections`

#### Scenario: a pinned lane count keeps the allowance {#testing/FR-1525/S2}
- **GIVEN** a pinned count of 8 lanes (`GATEHOUSE_TEST_LANES=8`), an allowance of 40 and 8 lanes that each ask for 10 cases
- **WHEN** the lanes are admitted
- **THEN** the cases held at once never pass 20, and a lane that waits is reported as held by DB connections

#### Scenario: a table's own figure wins and no figure leaves the run as it was {#testing/FR-1525/S3}
- **GIVEN** `GATEHOUSE_DB_CONNECTIONS` of 90 and a table whose `db_connections/0` returns 40, then the same run with the variable unset and no callback, and then with the variable `0` or `abc`
- **WHEN** each run is planned
- **THEN** the first plans 20 database cases, the second plans none and admits as before, and the third plans none
