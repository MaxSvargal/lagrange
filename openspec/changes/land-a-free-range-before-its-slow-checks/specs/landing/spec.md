## ADDED Requirements

### Requirement: `landing/FR-015` - a range without a held path lands before its slow checks

With `land: [checks_after: [unless: GLOBS]]` a landing whose range changes no path of `GLOBS` SHALL push after its merge, build, format, guards and the tests its range reaches, and SHALL leave the Ash sections, static and OpenSpec checks to the proof of the landed `main`, as an exception to `landing/FR-009`. A range that changes a path of `GLOBS` SHALL pass every check in front of the push, and the landing SHALL name that path. The guards SHALL run in front of every push.

#### Scenario: a range changes no held path {#landing/FR-015/S1}
- **GIVEN** a project that holds one directory, and a branch that changes another
- **WHEN** the branch lands
- **THEN** its tests and guards run, `main` holds it, and static did not run in front of the push

#### Scenario: a range changes a held path {#landing/FR-015/S2}
- **GIVEN** the same project, and a branch that changes the held directory
- **WHEN** the branch lands
- **THEN** the landing names the path and runs static in front of the push

### Requirement: `landing/FR-016` - a landing refuses only the test failures its base does not have

A landing whose tests fail SHALL run the failed files on the remote's `main` it merged, SHALL go on when each failure is there too, and SHALL refuse a failure that is not. A batch with such a failure SHALL split, and the branch that brings it SHALL be named while the others land. A test run stopped without a verdict SHALL end the landing without naming a branch.

#### Scenario: main already fails the test {#landing/FR-016/S1}
- **GIVEN** a test that fails on `main`, and a branch that changes another file
- **WHEN** the branch lands
- **THEN** it lands and the landing counts the failure `main` already has

#### Scenario: one branch of two brings a failure {#landing/FR-016/S2}
- **GIVEN** two branches, one with a test that fails and is not on `main`
- **WHEN** the batch lands
- **THEN** the other branch lands and the failing one is named
