## ADDED Requirements

### Requirement: `deployment/FR-12291` - heavy timers of a loop host never start in the same minute

The `loop_host` role SHALL give each of its heavy timers (the canary, the repack, the disk keeper, the sweep of `/tmp`, the full proof, the dependency check, the seat prune, the scratch sweep, the waste pass and the two reviews) a start of its own, so that by the defaults no two of them, their random delay included, start in one minute of any day. A heavy timer with a random delay SHALL keep the same delay at every start.

#### Scenario: two heavy timers never share a minute {#deployment/FR-12291/S1}
- **GIVEN** the role's default schedules
- **WHEN** the timers are rendered
- **THEN** the minutes one heavy timer may start in hold no minute of another

#### Scenario: the accounts of one timer stay apart {#deployment/FR-12291/S2}
- **GIVEN** a heavy timer with a random delay, which each account has
- **WHEN** it is rendered
- **THEN** the delay is fixed for the host, the account and the timer

### Requirement: `deployment/FR-12292` - a self converge waits for free memory

Before it takes a request, `lagrange-self-converge` SHALL wait while the host's available memory is under `lagrange_loop_self_converge_free_mb` (default 4096), for at most `lagrange_loop_self_converge_wait_s` seconds (default 900), and SHALL then converge. It SHALL print one line when it starts to wait and one when it goes on, each with the memory it read. Memory it cannot read SHALL NOT make it wait. After the wait it SHALL take the newest request.

#### Scenario: a converge waits until memory is free {#deployment/FR-12292/S1}
- **GIVEN** a request and a host with 1000 MB available, under the bound of 4096 MB
- **WHEN** the available memory rises over the bound
- **THEN** the play runs once, for the newest request, and the log names the memory it waited for

#### Scenario: a host that stays short of memory still converges {#deployment/FR-12292/S2}
- **GIVEN** a host that stays under the bound
- **WHEN** the longest wait is over
- **THEN** the play runs and the log says it goes on with too little free memory

### Requirement: `deployment/FR-12293` - the health probe lists the killed lanes

The probe of `lagrange-health-units` SHALL write, for each account, `lanes-ACCOUNT.txt` with one line for each `lane-NAME.service` whose last end of the last six hours was a failure and that is not active: the unit, the Unix time of that end and systemd's line about it. The steward's unit SHALL pass the directory of these files to the steward.

#### Scenario: a killed lane is listed and a running one is not {#deployment/FR-12293/S1}
- **GIVEN** two lanes the OOM killer ended, one of which runs again
- **WHEN** the probe runs
- **THEN** the file holds one line, for the lane that does not run, with the time and `Failed with result 'oom-kill'`

### Requirement: `deployment/FR-12294` - a lane has the OOM score of a loop run

The `loop_host` role SHALL give every `lane-NAME.service` of a loop account `OOMScoreAdjust=500`, the score of a loop run, by a drop-in the user manager applies to each unit of that name, whoever starts it.

#### Scenario: a lane unit takes the score of a loop run {#deployment/FR-12294/S1}
- **GIVEN** a loop account
- **WHEN** the role writes the account's slices
- **THEN** the drop-in of `lane-*.service` holds the score a loop run starts with, and the user manager reads it
