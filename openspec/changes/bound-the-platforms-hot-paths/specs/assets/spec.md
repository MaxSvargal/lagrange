## ADDED Requirements

### Requirement: `assets/FR-024` — materializing an asset does not hold it in memory

Writing a project's assets into a run's directory SHALL stream each one, and SHALL skip an asset already there.

#### Scenario: an asset past the buffered limit {#assets/FR-024/S1}
- **WHEN** a run's project holds a 100 MB asset
- **THEN** the run's directory has the whole file, and the process holding it never buffered the object

#### Scenario: a later stage of the same run {#assets/FR-024/S2}
- **WHEN** a stage starts and the run's directory already holds an asset
- **THEN** that asset is not downloaded again
