## ADDED Requirements

### Requirement: `verification/FR-9124` - mix fix retires the flows the framework dropped

A fix task shipped by `lagrange_engine` SHALL add each flow name that the `flow_steps` step reports as gone to the
`retired_flows:` option of the product's pipeline registry, sorted and without duplicates. A registry it cannot edit
safely SHALL be named and left unchanged.

#### Scenario: six gone flows are listed {#verification/FR-9124/S1}
- **GIVEN** a register naming six flows no module defines and a registry with `retired_flows: []`
- **WHEN** `mix fix` runs
- **THEN** the registry lists the six names sorted, and `mix lagrange.engine.flow_steps` prints `flow_steps: clean`

### Requirement: `verification/FR-9125` - mix fix lowers a falling ceiling and drops dead exemption rows

A fix shipped by `gatehouse` SHALL write the count into `openspec/internal-framework-references.ceiling` when the
count is lower than the ceiling, SHALL leave it when the count is equal or higher, and SHALL delete each
`copies.exemptions` row whose copy is gone, leaving every other row as it is.

#### Scenario: the ceiling falls to the count {#verification/FR-9125/S1}
- **GIVEN** a ceiling of 253 and a count of 247
- **WHEN** `mix fix` runs
- **THEN** the ceiling file holds 247

#### Scenario: a count over the ceiling is not written {#verification/FR-9125/S2}
- **GIVEN** a ceiling of 247 and a count of 250
- **WHEN** `mix fix` runs
- **THEN** the ceiling file still holds 247 and `framework_tier` still fails

#### Scenario: only a row with no copy is dropped {#verification/FR-9125/S3}
- **GIVEN** three exemption rows: two whose copy is gone, one whose copy is live
- **WHEN** `mix fix` runs
- **THEN** the file holds the live row alone

### Requirement: `verification/FR-9126` - the upgrade runs the fixes before precommit

`mix lagrange.upgrade` SHALL run `mix fix` after its playbook steps and before `precommit`, and its report SHALL list
the files the fix changed.

#### Scenario: the upgrade's precommit starts after the fix {#verification/FR-9126/S1}
- **GIVEN** an upgrade plan for a product with a falling ceiling
- **WHEN** the plan is printed with `--dry-run`
- **THEN** a `fix` step stands before `precommit`, and a run lists the ceiling file as changed
