## ADDED Requirements

### Requirement: `testing/FR-1541` - a product's invariants get their property from the shipped kit

The invariants kit of `testing/FR-1050` SHALL be compiled in the test build of every project that depends on `lagrange_resource`, so `assert_laws/2` (`testing/FR-1264`) SHALL run each invariant's property in a product as it does in `lagrange_resource` itself.

#### Scenario: a dependent runs an invariant's property {#testing/FR-1541/S1}
- **GIVEN** a project that depends on `lagrange_resource` and a resource with one invariant
- **WHEN** `assert_laws/2` runs over it
- **THEN** the invariant's property runs, and the run names its draw count

#### Scenario: a stripped check fails in a dependent {#testing/FR-1541/S2}
- **GIVEN** the same resource whose after-action check a test transformer removes
- **WHEN** `assert_laws/2` runs over it
- **THEN** it fails naming the invariant, with a shrunk run
