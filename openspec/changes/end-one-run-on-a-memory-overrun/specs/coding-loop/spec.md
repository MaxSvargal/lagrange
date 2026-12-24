## ADDED Requirements

### Requirement: `coding-loop/FR-12291` - a run ended by memory pressure is the machine's fault

The watch SHALL class a loop unit whose journal tail holds "Failed with result 'oom-kill'" as a platform end, also when
systemd has collected the unit and answers `Result=success`, so its restart waits the backoff and counts nothing
against the change.

#### Scenario: a collected unit {#coding-loop/FR-12291/S1}
- **GIVEN** a run unit that systemd-oomd ended and systemd collected
- **WHEN** the watch reads `Result=success` and the journal tail
- **THEN** the unit's class is `platform`
