## ADDED Requirements

### Requirement: `coding-loop/FR-1962` - a crash-looping loop unit is an alert, and the watch builds before it reads

The health pass SHALL raise one alert `restarts:ACCOUNT:UNIT` for a `lagrange-loop-*` unit of a loop account that restarted more than `restarts_15min` (default 3) times in the last 15 min, naming the count and the unit's last error line, and SHALL resolve it once the count is at or under the bound. Before each tick the watch SHALL run `mix compile` in its checkout, once per tree of `HEAD`; when the build fails it SHALL keep one `build` alert naming the tree, the exit status and the last error line, and SHALL hold its ticks without exiting until the tree moves. Only a build that exits 1 with a compiler error in its output (`== Compilation error`, `(CompileError)`, an `error:` line of the compiler) and no transport or seat failure of the remote build (`lacks these prerequisite commits`, `does not hold`, `waits for a seat`, an ssh failure) SHALL hold until the tree moves; any other failed build did not finish (exit 124 past a seat's wall time, 75 with no free seat, a transport failure, an exit with no compiler error) and SHALL hold only its own tick, the next tick building the same tree again under the same alert. Every held tick SHALL log one line naming the hold and when the watch builds again.

#### Scenario: a unit past 3 restarts is named with its last error {#coding-loop/FR-1962/S1}
- **GIVEN** the collector's `restarts-dev1.txt` lists `lagrange-loop-resher.service` with 4 restarts and an `UndefinedFunctionError` line, and `lagrange-loop-lagrange.service` with 3
- **WHEN** the health pass runs
- **THEN** one alert `restarts:dev1:lagrange-loop-resher.service` names 4 restarts and the error line; with the file empty it is gone

#### Scenario: a red build holds the watch until the tree moves {#coding-loop/FR-1962/S2}
- **GIVEN** a checkout whose build exits 1 with `** (CompileError) lib/a.ex:1: undefined function x/0`
- **WHEN** the watch ticks twice, then the tree moves and builds green
- **THEN** it builds once, holds both ticks and keeps one `build` alert naming the error line; on the new tree it builds once more, ticks and closes the alert; a green tree builds once however often it ticks

#### Scenario: a build that did not finish is retried at the next tick {#coding-loop/FR-1962/S3}
- **GIVEN** a checkout whose build exits 124 with `lane-gate: seat 2 of resher ran over its wall time of 3600 s; stopped` (or 75, or any exit whose output carries no compile error)
- **WHEN** the watch ticks twice on the same tree
- **THEN** each tick builds again, holds only that tick, and keeps one `build` alert naming the line; the first green build ticks and closes the alert

### Requirement: `coding-loop/FR-2059` - a loop start applies its pending loop migrations

When `mix lagrange.loop watch` or a `mix lagrange.loop run` other than `--dry-run` starts on a loop database that lacks loop migrations (`coding-loop/FR-512`), it SHALL apply them through the migration path `setup` uses, in the same order, log the first missing migration, and go on. When applying fails it SHALL refuse, naming the missing migration, the failure and `run mix lagrange.loop setup`. The start SHALL not prepare the database server or write the OS service unit; those stay with `setup`. Every other command keeps the refusal of `coding-loop/FR-512`.

#### Scenario: a watch start on a database one migration behind migrates and ticks {#coding-loop/FR-2059/S1}
- **GIVEN** a loop database without the migration `20261205145236_keep_an_inbox_cursor_per_client` and without its table
- **WHEN** `mix lagrange.loop watch --once` starts
- **THEN** it logs the missing migration, the migration is applied, the watch ticks, and no setup line (`the loop's database is ready`, the unit) is printed

#### Scenario: a migration that fails to apply refuses the start naming it {#coding-loop/FR-2059/S2}
- **GIVEN** a loop database without the record of `20261205145236_keep_an_inbox_cursor_per_client` whose `inbox_cursors` table already exists
- **WHEN** `mix lagrange.loop watch --once` starts
- **THEN** it exits with an error naming the migration, the failure about `inbox_cursors` and `run mix lagrange.loop setup`, and the migration stays unrecorded

### Requirement: `coding-loop/FR-1963` - the watch stops a run unit its loop no longer needs

At each tick in the unit start mode the watch SHALL read the active `lagrange-loop-<id>` units against their loops. A unit whose loop ended in the database SHALL be stopped once its loop recorded nothing for `stale_after` seconds. A unit whose loop is live, recorded nothing for `limit_wait` seconds, whose control group holds no process but the VM's, and whose turn waits neither on the usage limit nor on the load hold, SHALL be stopped and its loop SHALL end failed with an `orphaned` event, so its locks and slot free. Each stop SHALL be recorded as a `unit_stopped` event naming the reason.

#### Scenario: an ended loop's unit is stopped {#coding-loop/FR-1963/S1}
- **GIVEN** an active unit `lagrange-loop-<id>` whose loop ended failed
- **WHEN** the watch ticks
- **THEN** it stops the unit and records `unit_stopped` with `its loop already ended failed`

#### Scenario: a silent live loop with no agent ends as an orphan {#coding-loop/FR-1963/S2}
- **GIVEN** a live loop silent past `limit_wait` whose unit holds only the VM, and another whose unit also holds an agent process
- **WHEN** the watch ticks
- **THEN** the first unit is stopped and its loop ends failed with an `orphaned` event; the second is left alone

### Requirement: `coding-loop/FR-1944` - only a coder's park holds a stream

The stream breaker (`coding-loop/FR-031`) SHALL count in its window only converged tasks and the parks a coder caused. A harness fault, and a verdict whose run kind is other than `agent`, whose data names `environment`, `blocked_kind` or `hold`, whose verdict is `held`, or whose ask is the runner's `the base ...` or `the machine ...` ask, SHALL leave the window and its size.

#### Scenario: machine parks never hold a stream {#coding-loop/FR-1944/S1}
- **GIVEN** a stream with 6 converged tasks, a harness fault and six machine or wait parks
- **WHEN** the watch ticks
- **THEN** the stream is not held and its change starts

#### Scenario: four coder parks of ten still hold {#coding-loop/FR-1944/S2}
- **GIVEN** a stream with 6 converged tasks, a harness fault and 4 coder parks
- **WHEN** the watch ticks
- **THEN** the stream is held naming 0.4 of its last 10 tasks

### Requirement: `coding-loop/FR-1945` - a change whose newest loop ended with open tasks starts again

A change with open tasks whose newest code loop ended `converged` or `waiting`, and that no other wait of the tick names, SHALL get a wait line and SHALL start again: while one of its runs waits on an ask, the line SHALL name that run and its ask; while a code loop of it started at the base commit, the line SHALL say it starts again on the next one; otherwise the watch SHALL start it from its newest loop's branch.

#### Scenario: a converged change starts on the next base commit {#coding-loop/FR-1945/S1}
- **GIVEN** an approved change with open tasks whose newest loop converged at the base commit, and a change that depends on it
- **WHEN** the watch ticks, then the base moves and it ticks again
- **THEN** the first tick names it as starting again on the next base commit, in its dependant's line too; the second starts it from its loop's branch

#### Scenario: a waiting run's ask is named {#coding-loop/FR-1945/S2}
- **GIVEN** a change whose newest loop waits with one run asking `which currency does it post?`
- **WHEN** the base moves and the watch ticks
- **THEN** the change does not start and its line names the run and its ask

### Requirement: `coding-loop/FR-1946` - asks that no answer is needed for leave the inbox

At each tick a waiting run whose change has a code loop newer than the run's own SHALL be withdrawn with the reason `its loop was superseded by loop <id>`. A run parked by a harness fault SHALL be retried without an answer, as a moved base retries it (`coding-loop/FR-795`), once the host's load is under its cores and its disk is over the floor (`coding-loop/FR-691`).

#### Scenario: a superseded run's ask is withdrawn {#coding-loop/FR-1946/S1}
- **GIVEN** a run waiting in loop L1 of a change whose newer loop L2 failed
- **WHEN** the watch ticks
- **THEN** the run is withdrawn naming L2 and no run of the change waits

#### Scenario: a harness park is retried once the load falls {#coding-loop/FR-1946/S2}
- **GIVEN** a harness park on an unmoved base
- **WHEN** the watch ticks at a load over the host's cores, then under them
- **THEN** the first tick keeps the park; the second withdraws it and starts the change

### Requirement: `coding-loop/FR-1947` - an idle check host while work waits is an alert

The health pass SHALL raise `idle:HOST` for each check host while, for `idle_minutes` (default 15) of passes in a row, every check host's one-minute load is under a quarter of its CPUs, the loops run fewer than `idle_agents` (default 3) agent sessions, no usage refusal was placed in the last 15 min, and work waits: live loops on a turn hold, changes a watch may start (each watch records them with its tick), open asks or queued lanes. The alert SHALL name the load, the agents, the work and its top cause, a turn hold first, and SHALL resolve at the first pass that is not idle.

#### Scenario: an idle check host with waiting changes is named {#coding-loop/FR-1947/S1}
- **GIVEN** a check host at load 3.5 of 64, one agent session, and a watch that records 5 changes it may start, waiting on a claim
- **WHEN** the pass runs every 5 min for 15 min
- **THEN** the passes before 15 min raise nothing and the one at 15 min raises `idle:HOST` naming the 5 changes and the claim as the top cause

#### Scenario: a busy host, three agents or no work raise nothing {#coding-loop/FR-1947/S2}
- **GIVEN** the same watch, then a check host at load 20 of 64, then 3 agent sessions, then no waiting work
- **WHEN** the pass runs every 5 min for 15 min in each case
- **THEN** no `idle:` alert is raised

### Requirement: `coding-loop/FR-2105` - a run that waits with no recorded ask can still be answered

A waiting run whose ask is missing, empty or only whitespace SHALL be answerable as any other (`coding-loop/FR-206`): the answer SHALL be recorded and the run SHALL resume. Every place that shows or stores the ask SHALL read it trimmed, and a blank one as `the run waits with no recorded ask`, never as an empty text.

#### Scenario: a blank ask is answered and named {#coding-loop/FR-2105/S1}
- **GIVEN** a run that waits with an ask that is blank or only whitespace
- **WHEN** a client answers it
- **THEN** the answer is recorded and the run resumes; the inbox and the watch name it `the run waits with no recorded ask` instead of an empty text
