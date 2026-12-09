## ADDED Requirements

### Requirement: testing/FR-1836 A gate run never reads a build older than its sources

A gate run on the gate host SHALL rebuild any dependency build of the
checkout that is older than that dependency's sources in the tree under test.

#### Scenario: a changed path dependency is rebuilt {#testing/FR-1836/S1}

- **GIVEN** a warm clone whose `ops` build holds `lagrange_ops` from an older tree
- **WHEN** a run of a tree that changes a struct in `lagrange_ops` starts
- **THEN** `lagrange_ops` is rebuilt before `tree_guards` and no type warning names the old field
