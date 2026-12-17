## ADDED Requirements

### Requirement: `verification/FR-9169` - justify an agent budget by its effect

An agent budget SHALL identify its scope, unit, measurement and reason for the boundary. A historical size alone warrants advice. Blocking needs evidence of harm or a documented resource constraint and a check on a valid neighbour. Keep independent correctness checks effective. Review the budget when the workload or delivery mechanism changes.

#### Scenario: Description length is advisory {#verification/FR-9169/S1}
- **WHEN** model-invoked skill descriptions total 561 words against the 560 word reference
- **THEN** the finding gives the count and reference and does not fail the check

#### Scenario: Routing remains enforceable {#verification/FR-9169/S2}
- **WHEN** a user-invoked skill cannot be found through the configured router and the word reference is exceeded
- **THEN** the routing defect still blocks and the size finding remains advisory

#### Scenario: Independent repair survives {#verification/FR-9169/S3}
- **WHEN** many occurrences of one defect precede a different defect in a bounded repair prompt
- **THEN** both causes are visible before extra occurrences, with the available fix and a pointer to omitted details when a log is available
