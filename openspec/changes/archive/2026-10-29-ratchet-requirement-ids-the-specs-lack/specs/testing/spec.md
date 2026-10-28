## ADDED Requirements

### Requirement: `testing/FR-298` — requirement ids cited in source are held by a spec

The OpenSpec check SHALL count, per namespace, the requirement ids cited in
tracked source that no living spec, active change or upstream spec holds,
and SHALL fail when a namespace's count exceeds its committed ceiling. The
next-id allocator SHALL never answer a number that tracked source cites.

#### Scenario: a new unheld citation fails {#testing/FR-298/S1}
- **WHEN** a source file cites a requirement id no spec holds, raising its namespace's count above the ceiling
- **THEN** the check fails naming the file and the id

#### Scenario: allocation skips a cited number {#testing/FR-298/S2}
- **WHEN** source cites `deployment/FR-075` and no spec holds it
- **THEN** the next deployment id is above every cited and held number
