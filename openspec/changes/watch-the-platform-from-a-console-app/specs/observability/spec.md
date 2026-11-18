## ADDED Requirements

### Requirement: `observability/FR-022` - a loop host reports its changes, holds, asks and task runs as state

A host that runs a coding loop SHALL report, once a minute, one state record per open OpenSpec change of each repository it serves (status, level, depends_on and days in status), per open hold, per open ask and per running task run, and SHALL report a closed subject once with the value `closed`. Its gate runs SHALL keep arriving as events through the forwarded event log.

#### Scenario: a change moving to in-progress is one state change {#observability/FR-022/S1}
- **GIVEN** a loop host whose repository holds change `c1` with status `approved`
- **WHEN** the loop claims `c1` and the host reports twice in the next two minutes
- **THEN** the subject `openspec.change/c1` reads `in-progress` and its history holds one change, from `approved` to `in-progress`

#### Scenario: a lifted hold is reported closed once {#observability/FR-022/S2}
- **GIVEN** an open hold on change `c2` reported as state
- **WHEN** the hold is lifted and the host reports three times
- **THEN** the subject of that hold reads `closed` and its history holds one change to `closed`
