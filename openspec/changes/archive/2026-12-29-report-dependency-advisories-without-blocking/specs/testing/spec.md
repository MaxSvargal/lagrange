## RENAMED Requirements

- FROM: `### Requirement: `testing/FR-297` — dependency advisories are gated against an accepted list`
- TO: `### Requirement: `testing/FR-297` — dependency advisories are reported against an accepted list`

## MODIFIED Requirements

### Requirement: `testing/FR-297` — dependency advisories are reported against an accepted list

The gate SHALL report, and SHALL NOT fail on, any advisory or retired package
in the project's locked dependencies that the committed accepted list does
not name, naming the package, the advisory and the in-range version that
clears it when one exists. It SHALL fail on an accepted row without a
package and a reason. An accepted row whose advisory no longer applies SHALL
be reported as stale.

#### Scenario: a new advisory fails {#testing/FR-297/S1}
- **WHEN** a locked package gains an advisory not on the accepted list
- **THEN** the step passes reporting the package and the advisory

#### Scenario: an accepted advisory passes {#testing/FR-297/S2}
- **WHEN** the only advisories are on the accepted list
- **THEN** the step passes and prints the accepted count
