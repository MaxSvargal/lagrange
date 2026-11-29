## ADDED Requirements

### Requirement: `coding-loop/FR-1884` - the loop records each session it starts

`Lagrange.Loop.Sessions` SHALL keep one record per agent CLI session the loop starts or a launcher adds: its id, kind (`coder`, `reviewer` or `lane`), account, Unix user, working directory, model, flags, log path, state and resume count. A slot turn SHALL be recorded after each run with its state `limited` when the turn ended on a usage limit refusal. `mix lagrange.loop sessions add ID` SHALL record a lane, and `mix lagrange.loop sessions` SHALL list every record, one line each.

#### Scenario: an added lane session is listed with its fields {#coding-loop/FR-1884/S1}
- **GIVEN** no session record
- **WHEN** a lane session is added with its account, cwd, model, flags and log path
- **THEN** the listing holds one line naming each of them and the state `running`

#### Scenario: a refused slot turn is recorded as limited {#coding-loop/FR-1884/S2}
- **GIVEN** a fake agent whose turn ends on a usage limit refusal with a reset
- **WHEN** a slot turn runs through `Lagrange.Loop.Accounts`
- **THEN** the session's record names the turn's account, cwd, model and the state `limited`

### Requirement: `coding-loop/FR-1885` - a session the usage limit stopped is resumed at the reset

When the part of a recorded session's log after its last marker line ends on the agent CLI's usage limit line, the loop SHALL read the reset from it and SHALL, at the reset plus `resume_margin_seconds`, append a marker line to the log and then resume the same session id with the same model and flags and a fixed continue prompt, its output appended to the same log. A slot turn refused by a limit SHALL be called again on its refused session id with the continue prompt.

#### Scenario: a lane resumes after its reset, not before {#coding-loop/FR-1885/S1}
- **GIVEN** a lane session whose log ends "You've hit your 5-hour limit - resets 11:10pm (Europe/Moscow)", written at 18:00Z, a zone offset of +0300, a margin of 120 s, a fake clock and a fake runner
- **WHEN** the pass runs at 20:11Z and again at 20:13Z
- **THEN** the first pass starts nothing and records the session waiting until 20:12Z, and the second appends the marker and starts the runner once with the session id, its flags, its model, the continue prompt and the log

#### Scenario: the old limit line is not read again after the marker {#coding-loop/FR-1885/S2}
- **GIVEN** the resumed session of S1, its log holding the marker after the limit line
- **WHEN** the pass runs again later
- **THEN** the runner is not started again and the session stays `resumed`

#### Scenario: a refused slot turn is called again on its session {#coding-loop/FR-1885/S3}
- **GIVEN** a fake agent that refuses the first turn on a usage limit whose reset is past, then answers
- **WHEN** the turn runs through `Lagrange.Loop.Accounts`
- **THEN** the second call carries the refused session id as `resume` and the continue prompt

### Requirement: `coding-loop/FR-1886` - resumes are bounded

A session SHALL be resumed at most `session_resumes` times (default 3) and SHALL then be `given_up`. A session whose log after its last marker holds a DONE or FAILED line SHALL be `ended` and never resumed. A session whose account is held past its reset SHALL wait until the hold's end plus the margin.

#### Scenario: the resume count stops at the setting {#coding-loop/FR-1886/S1}
- **GIVEN** a lane session limited again after each resume and `session_resumes: 2`
- **WHEN** the pass runs after each of three resets
- **THEN** the runner starts twice and the session is `given_up`

#### Scenario: a finished session is never resumed {#coding-loop/FR-1886/S2}
- **GIVEN** a lane session whose log ends on a limit line after a line `LGX-DONE abc123 change`
- **WHEN** the pass runs after the reset
- **THEN** the runner is not started and the session is `ended`

#### Scenario: a held account waits for its hold {#coding-loop/FR-1886/S3}
- **GIVEN** a lane session whose reset is past and whose account has a limit hold one hour later
- **WHEN** the pass runs before the hold's end and after it
- **THEN** the runner starts only after the hold's end plus the margin

### Requirement: `coding-loop/FR-1887` - the health pass names sessions waiting on a reset and failed resumes

The health pass SHALL run the resume step before its checks and SHALL add one finding per session waiting on a reset (key `session:waiting:ID`, naming the kind, the account, the resume time and the log) and one per session whose resume failed or ran out of resumes (key `session:failed:ID`, naming the reason). Each finding SHALL be an alert item by `coding-loop/FR-1617` and resolve when the state leaves.

#### Scenario: a waiting session is one alert until it resumes {#coding-loop/FR-1887/S1}
- **GIVEN** a lane session waiting on its reset
- **WHEN** the health pass runs before and after the resume
- **THEN** the first pass opens the alert `session:waiting:ID` naming the account and the resume time, and the second resolves it

#### Scenario: a failed resume is an alert {#coding-loop/FR-1887/S2}
- **GIVEN** a fake runner that fails to start
- **WHEN** the health pass runs after the reset
- **THEN** the session is `resume_failed` and an alert `session:failed:ID` names the runner's reason
