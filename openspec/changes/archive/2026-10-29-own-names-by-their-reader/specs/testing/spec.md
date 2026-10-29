## ADDED Requirements

### Requirement: `testing/FR-292` — a renamed tooling variable has a one-pin window

A tooling or test variable renamed from `AXONN_X` to `LAGRANGE_X` SHALL be
read as `LAGRANGE_X`, else `AXONN_X`, for the pin that renames it, and
framework code that sets it for a child process SHALL set both names in that
pin. The advisory lock that serializes test-role setup SHALL be
`lagrange_test_roles`.

#### Scenario: the old name still works for one pin {#testing/FR-292/S1}
- **WHEN** a product suite exports only `AXONN_TEST_DB_PORT`
- **THEN** the test kit connects on that port

#### Scenario: the new name wins {#testing/FR-292/S2}
- **WHEN** both `LAGRANGE_TEST_DB_PORT` and `AXONN_TEST_DB_PORT` are set and differ
- **THEN** the test kit uses `LAGRANGE_TEST_DB_PORT`

#### Scenario: suites on the old and new pin share one Postgres {#testing/FR-292/S3}
- **WHEN** a suite on the old pin and a suite on the renaming pin set up test roles on one Postgres at the same time
- **THEN** their role setup runs one after the other
