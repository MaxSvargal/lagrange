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

### Requirement: `platform/FR-129` — a git-pinned dependency's ref sits in a release tag

Each git-pinned dependency's ref SHALL be an ancestor of, or equal to, a release tag of that dependency. A pin row MAY waive this with an owner and an end date. The gate SHALL fail a ref that no release tag holds and no live waiver covers, naming the dependency, the ref and the newest release tag on the row's branch.

#### Scenario: an untagged ref {#platform/FR-129/S1}
- **GIVEN** a pin row with no tag waiver and a ref that no release tag holds
- **WHEN** the gate runs
- **THEN** it fails naming the dependency, the ref and the newest release tag on the row's branch

#### Scenario: a tag cut without the pinned commit {#platform/FR-129/S2}
- **GIVEN** a release tag on `main` whose history lacks the pinned ref
- **WHEN** the gate runs
- **THEN** that tag does not satisfy the check, and the gate fails

#### Scenario: a tagged ref {#platform/FR-129/S3}
- **GIVEN** a ref that a release tag holds
- **WHEN** the gate runs
- **THEN** it passes

#### Scenario: a waived tag {#platform/FR-129/S4}
- **GIVEN** a row waiving the tag with an owner and an end date still ahead
- **WHEN** the gate runs on an untagged ref
- **THEN** it passes and reports the row as debt

