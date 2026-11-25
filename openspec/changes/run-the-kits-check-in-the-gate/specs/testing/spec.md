## ADDED Requirements

### Requirement: `testing/FR-1542` - the kits check runs as a task and a gate step

`mix lagrange_test_kit.kits` SHALL run the kits check of `testing/FR-1267`
over the project's applications and SHALL print one line per finding,
naming the package and extension or the kit, the law and the missing part.
Until the project sets `kits: :gate` it SHALL exit 0; with it, a finding
SHALL exit non-zero. Lagrange's precommit SHALL run the task in gate mode.

#### Scenario: a finding is reported {#testing/FR-1542/S1}
- **GIVEN** a fixture kit whose one law names no mutant
- **WHEN** `mix lagrange_test_kit.kits` runs
- **THEN** it prints the kit, the law's key and `mutant`, and exits 0

#### Scenario: the gate mode fails {#testing/FR-1542/S2}
- **GIVEN** the same kit and `kits: :gate`
- **WHEN** the task runs
- **THEN** it exits non-zero naming the kit and the law
