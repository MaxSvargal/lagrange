## ADDED Requirements

### Requirement: `testing/FR-931` — a frozen capability does not grow

A capability declared frozen SHALL NOT gain a requirement in a change, unless that change removes as many from it or states a reason on the delta.

#### Scenario: growth {#testing/FR-931/S1}
- **WHEN** a change adds a requirement to a frozen capability and removes none
- **THEN** the check fails and names the requirement

#### Scenario: a stated reason {#testing/FR-931/S2}
- **WHEN** that delta states a reason
- **THEN** the check passes and prints the reason

### Requirement: `testing/FR-932` — a spec's size limit binds

The gate SHALL fail when a living spec is over its row, or has no row.

#### Scenario: over the row {#testing/FR-932/S1}
- **WHEN** a spec's bytes exceed its row
- **THEN** the gate fails and names the spec and its overage

#### Scenario: no row {#testing/FR-932/S2}
- **WHEN** a living spec has no row
- **THEN** the gate fails and names the spec
