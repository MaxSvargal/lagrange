## ADDED Requirements

### Requirement: `deployment/FR-12307` - a run cut before its end counts at the fallback of its gate at least

Where `deployment/FR-12301` reads the rows of `LANE_GATE_LOGS/runs.tsv`, a row whose OOM column holds `-`, which is a run that ended before its unit read its own cost, SHALL count at its recorded memory or at the fallback of `deployment/FR-1586` for its gate, whichever is larger. A row of a run that ended by itself, and a row without that column, SHALL count as before.

#### Scenario: cut runs do not lower the expected memory {#deployment/FR-12307/S1}
- **GIVEN** `MemAvailable` of 9000 MB and five recorded `precommit` runs with 3300 MB anonymous and `-` in the OOM column
- **WHEN** a `precommit` bundle arrives with a seat free
- **THEN** it exits 75 with `under the peak 6144 MB`; with 7000 MB in those rows it says `under the peak 7000 MB`

#### Scenario: a run that ended by itself counts as recorded {#deployment/FR-12307/S2}
- **GIVEN** the same memory and rows with 0 in the OOM column
- **WHEN** a `precommit` bundle arrives with a seat free
- **THEN** it is admitted
