## ADDED Requirements

### Requirement: `coding-loop/FR-1879` - the steward holds a run that waits on another change and resumes it when that change lands

A policy entry with `action: :answer` and `limits: [rule: "waits_on_change"]` SHALL answer an open orchestrator ask that names another existing change as its blocker with "hold until CHANGE lands", ending with `(steward rule waits_on_change)`, and SHALL record the hold. On a later pass in which CHANGE is archived on main or a `landed` event names it, the steward SHALL answer the same run "CHANGE landed: merge main and go on" and clear the hold. An ask whose named change is already landed, absent or the run's own SHALL be skipped without being recorded as done. The hold and the resume SHALL count against the entry's `per_run` and the day's `answers_per_day`, and a hold older than `hold_days` (default 7) SHALL escalate once as `stale_hold`. A run withdrawn or closed while held SHALL drop its hold. The entry SHALL go live through the shadow trial of `coding-loop/FR-1655`.

#### Scenario: a wait on an open change is held and then resumed {#coding-loop/FR-1879/S1}
- **GIVEN** a live entry and an open ask of run R "blocked: depends on change C, not yet on main", C open on main
- **WHEN** a pass runs, then C is archived on main and a second pass runs
- **THEN** the first pass answers R with the hold text and records the hold, and the second answers R "C landed: merge main and go on" once and clears the hold

#### Scenario: an ask that cannot be held is skipped {#coding-loop/FR-1879/S2}
- **GIVEN** open asks naming a change already archived, a change that does not exist and the run's own change
- **WHEN** a pass runs
- **THEN** none is answered and none is recorded as done

#### Scenario: a hold that never ends escalates once {#coding-loop/FR-1879/S3}
- **GIVEN** a hold older than `hold_days` whose change has not landed, and a run closed while held
- **WHEN** two passes run
- **THEN** one `stale_hold` escalation is made for the first, the hold of the second is dropped, and neither is answered again

### Requirement: `coding-loop/FR-1880` - each hold, resume and stale hold leaves an audit row

The steward SHALL write one digest row for each hold, resume, drop and stale hold of `coding-loop/FR-1879`, naming the run, the change and the ask id.

#### Scenario: the digest names every step {#coding-loop/FR-1880/S1}
- **GIVEN** the holds, resume, drop and stale hold of the scenarios of `coding-loop/FR-1879`
- **WHEN** the day's digest is read
- **THEN** it has one row for each, each naming the run, the change and the ask id
