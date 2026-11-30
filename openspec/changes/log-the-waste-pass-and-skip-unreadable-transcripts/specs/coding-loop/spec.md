## ADDED Requirements

### Requirement: `coding-loop/FR-1965` - the waste pass skips a transcript it cannot read, and a failed unit's alert carries its last log line

The nightly waste pass SHALL name each transcript it cannot read on stderr as `unread PATH: reason`, SHALL record the readable ones and SHALL exit 0. The health finding of a failed system unit SHALL end with `; last line of UNIT: TEXT` when the collector wrote that unit's last log line, and SHALL not for a unit with none.

#### Scenario: an unreadable transcript {#coding-loop/FR-1965/S1}
- **GIVEN** one readable transcript and one that cannot be read
- **WHEN** the pass runs
- **THEN** the readable session is recorded, stderr names the other with its reason and nothing raises

#### Scenario: the last line in the alert {#coding-loop/FR-1965/S2}
- **GIVEN** two failed system units and a collector line for the first
- **WHEN** the health pass reads the units directory
- **THEN** the first unit's cause ends with its last line and the second's has none
