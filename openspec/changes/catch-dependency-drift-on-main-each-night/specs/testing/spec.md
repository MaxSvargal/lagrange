## ADDED Requirements

### Requirement: `testing/FR-1385` - the drift report names the bumps the locked dependencies need

`mix gatehouse.deps_drift` SHALL print one candidate for each finding the
audit of `testing/FR-297` fails on, with the package, the lock, the locked
version and the first version that clears it when the advisory names one,
and one candidate for each direct dependency of each audited project whose
latest release lies outside its requirement, with the requirement and that
release. `--json` SHALL print the candidates as a JSON list instead. The
task SHALL exit 0 whatever it finds, and SHALL exit non-zero only when an
audit or `mix hex.outdated` cannot run, naming which. `testing/FR-297` and
the accepted list SHALL be read as they are and not changed.

#### Scenario: an unaccepted advisory is a candidate {#testing/FR-1385/S1}
- **GIVEN** a lock holding `idna` 6.1.1 and an advisory against it first patched in 6.1.2 that `deps.accepted` does not name
- **WHEN** `mix gatehouse.deps_drift --json` runs
- **THEN** it prints a candidate for `idna` with the lock, 6.1.1, 6.1.2 and the advisory id, and exits 0

#### Scenario: an accepted advisory is no candidate {#testing/FR-1385/S2}
- **GIVEN** the advisory of S1 named in `deps.accepted`
- **WHEN** the task runs
- **THEN** it prints no candidate for `idna`

#### Scenario: a breaking release of a direct dependency is a candidate {#testing/FR-1385/S3}
- **GIVEN** a direct dependency required as `~> 1.4` whose latest release is 2.0.0, and a transitive dependency whose latest release lies outside its parent's requirement
- **WHEN** the task runs
- **THEN** it prints a candidate for the direct dependency with `~> 1.4` and 2.0.0, and none for the transitive one

#### Scenario: an audit that cannot run fails the task {#testing/FR-1385/S4}
- **GIVEN** an advisory feed that cannot be fetched
- **WHEN** the task runs
- **THEN** it exits non-zero naming the audit that could not run
