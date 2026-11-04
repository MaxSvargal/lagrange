## ADDED Requirements

### Requirement: `verification/FR-1015` — a module an open change uses and another adds is a dependency

The status check SHALL report an open change A that uses a module the
tree does not define while an open change B's contract lists it under
`resources:` with `operation: added`, when B is not reachable from A
through `depends_on`, naming A, B and the module. A use SHALL be a
backticked module name in A's proposal, design, tasks or specs outside
fenced code, or a relationship `destination:` in A's contract. Two open
contracts adding one module SHALL be reported naming both.
`mix gatehouse.openspec.status --fix` SHALL add B to A's `depends_on`
and change nothing else in the file.

#### Scenario: a missing dependency {#verification/FR-1015/S1}
- **GIVEN** open change B whose contract adds `App.Ledger`, and open change A whose tasks name `App.Ledger` and whose `depends_on` is empty
- **WHEN** the status check runs
- **THEN** it fails naming A, B and `App.Ledger`, and after `--fix` A's `depends_on` holds B and its other lines are unchanged

#### Scenario: reached through another change {#verification/FR-1015/S2}
- **GIVEN** A depends on C and C depends on B, which adds the module A names
- **WHEN** the status check runs
- **THEN** it reports nothing for A

#### Scenario: a module already in the tree {#verification/FR-1015/S3}
- **GIVEN** A names `App.Accounts`, which the tree defines, and B's contract lists it as `modified`
- **WHEN** the status check runs
- **THEN** it reports nothing for A

#### Scenario: two adders {#verification/FR-1015/S4}
- **WHEN** two open contracts both add `App.Ledger`
- **THEN** the check fails naming both changes, and `--fix` adds no dependency for that module
