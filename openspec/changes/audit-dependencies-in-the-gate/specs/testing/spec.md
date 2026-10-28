## ADDED Requirements

### Requirement: `testing/FR-297` — dependency advisories are gated against an accepted list

The prepush gate SHALL fail on any advisory or retired package in the
project's locked dependencies that the committed accepted list does not
name, naming the package, the advisory and the in-range version that clears
it when one exists. An accepted row whose advisory no longer applies SHALL
be reported as stale.

#### Scenario: a new advisory fails {#testing/FR-297/S1}
- **WHEN** a locked package gains an advisory not on the accepted list
- **THEN** the step fails naming the package and the advisory

#### Scenario: an accepted advisory passes {#testing/FR-297/S2}
- **WHEN** the only advisories are on the accepted list
- **THEN** the step passes and prints the accepted count
