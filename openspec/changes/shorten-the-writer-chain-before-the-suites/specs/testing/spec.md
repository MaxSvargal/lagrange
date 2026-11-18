## ADDED Requirements

### Requirement: `testing/FR-1363` - the kernel packages compile once and the starter runs beside the suites

In Lagrange's push gate, the step that runs the boundary compiler SHALL compile each kernel package that must compile alone with warnings as errors and SHALL report a warning there as that package failing to compile alone, so no other step compiles those packages again. The starter product check SHALL be its own step that runs after the boundary step and beside the suites, which SHALL NOT wait for it, and a red starter check SHALL fail the gate.

#### Scenario: the suites start before the starter ends {#testing/FR-1363/S1}
- **GIVEN** the push gate's steps with a starter step that is held until released
- **WHEN** the gate runs
- **THEN** the suites start while the starter is held, and the gate ends only after the starter is released

#### Scenario: a kernel warning fails the boundary step by name {#testing/FR-1363/S2}
- **GIVEN** a fixture kernel package whose module compiles with one warning and no boundary finding
- **WHEN** the boundary step runs
- **THEN** it fails naming that package as not compiling alone and the warning, and no other step compiled that package

#### Scenario: a red starter fails the gate {#testing/FR-1363/S3}
- **GIVEN** the gate of S1 whose starter step fails
- **WHEN** the gate runs
- **THEN** the suites run to their end, the summary names `starter` with its fix, and the gate exits non-zero

#### Scenario: no compile-alone step in the push list {#testing/FR-1363/S4}
- **GIVEN** the push gate's step list
- **WHEN** it is read
- **THEN** it holds a `starter` step and no `packages compile alone` step, and the suites' needs are `compile`, the boundary step, `gettext` and `ash_codegen`
