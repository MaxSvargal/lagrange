## ADDED Requirements

### Requirement: `deployment/FR-092` — each maintenance pass leaves its counts in the journal

Every storage-reclaim pass and every run-history compaction pass SHALL log
one line at info level when it ends, naming the pass and its counts, so a
production reading needs neither tracing nor a database query.

#### Scenario: a reclaim pass logs what it found and reclaimed {#deployment/FR-092/S1}
- **GIVEN** one orphaned store past its grace and one within it
- **WHEN** a reclaim pass runs
- **THEN** one line names the pass with 1 reclaimed and 1 outstanding

#### Scenario: a compaction pass logs what it archived {#deployment/FR-092/S2}
- **GIVEN** two runs idle past the retention window and one that is not
- **WHEN** a compaction pass runs
- **THEN** one line names the pass with 2 runs archived and their event count
