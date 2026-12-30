## ADDED Requirements

### Requirement: `coding-loop/FR-12464` - a red batch refuses only its culprit

When the landing of more than one lane (`coding-loop/FR-12438`) ends in a red that names none of its branches, and it
is neither a conflict nor left for later, the steward SHALL refuse none of the lanes it says so of. The next landing
that the host takes SHALL hold at most half as many lanes, rounded up, and so on until a red lane lands alone, which is
refused as a batch of one is. Once a landing is not narrowed again, the next one SHALL take the usual number of lanes.

#### Scenario: a shared red refuses only its culprit {#coding-loop/FR-12464/S1}
- **GIVEN** three done lanes, one of which turns any landing that holds it red without naming a branch
- **WHEN** the steward passes until every lane has ended
- **THEN** the other two are landed, the culprit alone is refused with one orchestrator item, and no item names the others

#### Scenario: a busy host keeps the batch narrow {#coding-loop/FR-12464/S2}
- **GIVEN** a batch of three that went red without naming a branch
- **WHEN** the next pass finds the host busy and the one after it lands
- **THEN** that landing holds two lanes
