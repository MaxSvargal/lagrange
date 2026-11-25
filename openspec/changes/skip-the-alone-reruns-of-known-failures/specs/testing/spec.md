## ADDED Requirements

### Requirement: `testing/FR-1509` - a known failure is not rerun alone

A test step SHALL NOT rerun alone a failed test named by the lane table's `known_failures/1`, SHALL report it as a known failure, and SHALL keep it among the lane's failed tests for the product's ledger. A table that exports no `known_failures/1` SHALL rerun every failed test as before.

#### Scenario: a listed failure is not rerun {#testing/FR-1509/S1}
- **GIVEN** a lane that fails tests A and B, and a table whose `known_failures/1` lists A
- **WHEN** the step reruns failures
- **THEN** B is rerun alone, A is not, and A is reported as a known failure among the lane's failed tests

#### Scenario: no callback reruns all {#testing/FR-1509/S2}
- **GIVEN** the same lane and a table without `known_failures/1`
- **WHEN** the step reruns failures
- **THEN** both A and B are rerun alone
