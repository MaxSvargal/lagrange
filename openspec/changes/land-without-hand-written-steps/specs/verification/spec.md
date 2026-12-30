## ADDED Requirements

### Requirement: `verification/FR-12276` - the tree check judges from the newer base

`mix gatehouse.openspec.tree_check SHA` SHALL take as its base the newer of the points where SHA left the base ref and where it left that ref's upstream, and the upstream's when neither holds the other. A base ref that holds SHA itself SHALL be no base; with no other, every finding counts.

#### Scenario: an old upstream or an old local ref {#verification/FR-12276/S1}
- **GIVEN** a finding on `main` and a clean lane commit on top of it
- **WHEN** either the ref or its upstream is behind that `main`
- **THEN** the check passes, and it fails when both are behind
