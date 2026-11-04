## ADDED Requirements

### Requirement: `platform/FR-109` — a git-pinned dependency's ref sits on its release line

Each git-pinned dependency's ref SHALL be reachable from a branch that the dependency's pin row names. A row naming a branch other than the dependency's release branch SHALL carry an owner and an end date. The gate SHALL fail a ref that no named branch holds, naming the dependency, the ref and the branches that do hold it.

#### Scenario: a ref on a side branch only {#platform/FR-109/S1}
- **GIVEN** a pin row naming `main` for a dependency whose ref only `sandbox-gateway` holds
- **WHEN** the gate runs
- **THEN** it fails naming the dependency, the ref and `sandbox-gateway`

#### Scenario: recorded debt {#platform/FR-109/S2}
- **GIVEN** a row naming `sandbox-gateway` with an owner and an end date still ahead
- **WHEN** the gate runs on that ref
- **THEN** it passes and reports the row as debt

#### Scenario: a ref on the release branch {#platform/FR-109/S3}
- **GIVEN** a row naming `main` and a ref that `main` holds
- **WHEN** the gate runs
- **THEN** it passes
