## ADDED Requirements

### Requirement: `coding-loop/FR-1913` - the health pass times an hourly end-to-end canary

Given the checkout and the mirror of the canary repository, the health pass (`coding-loop/FR-1616`) SHALL read the time of each stage of the newest canary round from existing records: `started`, the newest commit on the mirror's main whose subject starts `canary: start`; `picked`, the first task run of the checkout since then; `coded`, the first `turn` event since the pick; `gated`, the first green `gate_run` event routed `remote` since the turn; `landed`, the first `train_landed` event since the gate; `seen`, the first steward decision-log row of the repository since the landing. Each stage SHALL have a fixed bound counted from the stage before it (15, 45, 45, 60 and 60 minutes). The pass SHALL find one alert `canary:STAGE` for the first stage with no time whose bound has passed, and no finding for the stages after it. A round whose stages all came SHALL be found as `canary:started` only when its start is older than 2 hours; no round at all SHALL be `canary:started`. Each finding SHALL be an alert item of `coding-loop/FR-1617`.

#### Scenario: a round in its bounds {#coding-loop/FR-1913/S1}
- **GIVEN** stage times each inside the bound from the stage before
- **WHEN** the canary's findings are read
- **THEN** there is none, also while a missing stage is still inside its bound

#### Scenario: the first late stage names itself {#coding-loop/FR-1913/S2}
- **GIVEN** a round whose stages stop at one stage, its bound passed, and a later stage's time present
- **WHEN** the canary's findings are read
- **THEN** there is exactly one finding, `canary:STAGE` of the first missing stage, with its cause, evidence and act

#### Scenario: no new round {#coding-loop/FR-1913/S3}
- **GIVEN** no round, or a round whose stages all came 121 minutes after its start
- **WHEN** the canary's findings are read
- **THEN** the finding is `canary:started`; at 119 minutes there is none

#### Scenario: the steward sees the repository {#coding-loop/FR-1913/S4}
- **GIVEN** a decision log with rows of the canary repository before and after the landing
- **WHEN** the `seen` stage is read
- **THEN** it is the first row of the repository at or after the landing, and none when every row is earlier

### Requirement: `coding-loop/FR-1914` - the health pass checks the host SLOs

With `--slo`, the health pass SHALL read each host SLO as one number from an existing record and find `slo:NAME` when it is over its one bound: `green_to_landed`, the longest `lead_s` of the landings of the last 24 hours in the land stores of the loop checkouts (bound 7200 s); `oldest_queued`, the age of the oldest queued train entry (bound 7200 s); `check_host_idle`, how long an open `load:` hold has held turns back since the later of its start and the newest `gate_run` routed `remote` (bound 1800 s); `steward_answers:REPO`, the `ok` results of each repository the steward's decision log names in the last 24 hours, checkout rows aside (at least 1); `stuck_sessions`, the running task runs with no event for over an hour (bound 0). The free disk SLO SHALL be the disk floor of `coding-loop/FR-1659`. A number with no record SHALL give no finding. Each finding SHALL be an alert item of `coding-loop/FR-1617`.

#### Scenario: green to landed {#coding-loop/FR-1914/S1}
- **GIVEN** landed outcomes of 600 s and 9000 s leads in 24 h, one older and a failed one
- **WHEN** the SLO is read
- **THEN** it is 9000 and finds `slo:green_to_landed`; 7200 finds none

#### Scenario: the oldest train entry {#coding-loop/FR-1914/S2}
- **GIVEN** queue entries queued 100 s and 8000 s ago
- **WHEN** the SLO is read
- **THEN** it is 8000 and finds `slo:oldest_queued`; an empty queue finds none

#### Scenario: the check host idle while this host holds turns {#coding-loop/FR-1914/S3}
- **GIVEN** a load hold open for an hour and remote gates 600 s and 5000 s ago
- **WHEN** the SLO is read
- **THEN** it is 600; with no remote gate it is 3600; with no open hold there is no number; over 1800 finds `slo:check_host_idle`

#### Scenario: a repository the steward did not answer {#coding-loop/FR-1914/S4}
- **GIVEN** a decision log with an ok answer for lagrange and only a checkout row, a failure and a 25-hour-old answer for resher
- **WHEN** the SLO is read
- **THEN** lagrange counts 1, resher 0, and the one finding is `slo:steward_answers:resher`

#### Scenario: stuck sessions {#coding-loop/FR-1914/S5}
- **GIVEN** three running sessions whose newest records are 3601 s, 60 s and 7200 s old
- **WHEN** the SLO is read
- **THEN** it is 2 and finds `slo:stuck_sessions`, and every breach carries its cause, evidence and act
