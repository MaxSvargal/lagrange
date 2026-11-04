## ADDED Requirements

### Requirement: `testing/FR-931` — a frozen capability does not grow

A capability declared frozen SHALL NOT gain a requirement in a change, unless that change removes as many from it or states a reason on the delta.

#### Scenario: growth {#testing/FR-931/S1}
- **WHEN** a change adds a requirement to a frozen capability and removes none
- **THEN** the check fails and names the requirement

#### Scenario: a stated reason {#testing/FR-931/S2}
- **WHEN** that delta states a reason
- **THEN** the check passes and prints the reason

### Requirement: `testing/FR-932` — every living spec has a real size row

Every living spec SHALL have a row in `bytes.ceiling` set to a measured
size. A spec over its row, or with no row, SHALL end the step `warned` and
name the spec, as `testing/FR-059` reports every ceiling. The growth of a
frozen capability is held by `testing/FR-931`, not by its bytes.

#### Scenario: over the row {#testing/FR-932/S1}
- **WHEN** a spec's bytes exceed its row
- **THEN** the step ends `warned` and names the spec and its overage

#### Scenario: no row {#testing/FR-932/S2}
- **WHEN** a living spec has no row
- **THEN** the step ends `warned` and names the spec
