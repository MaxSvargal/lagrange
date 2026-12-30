## ADDED Requirements

### Requirement: `coding-loop/FR-1956` - an invariant checker runs outside the loop and is watched

The loop host SHALL evaluate the invariant set of `Lagrange.Loop.Invariants` every health period from the root collector's files and the health pass, and neither SHALL load a product checkout's `_build`. The collector SHALL write a heartbeat each period, and the check host SHALL raise a person alert when that heartbeat is older than 10 minutes. An alert item that the orchestrator inbox has not read for 30 minutes SHALL also be written to the person channel the host profile names.

#### Scenario: an unread alert reaches the person channel {#coding-loop/FR-1956/S1}
- **GIVEN** an open alert item raised 31 minutes ago that no inbox read has returned, and a fake person channel
- **WHEN** the health pass runs
- **THEN** the person channel holds one message naming the alert, and a second pass writes no second message for it

#### Scenario: a stale heartbeat is a person alert {#coding-loop/FR-1956/S2}
- **GIVEN** a heartbeat file written 11 minutes ago and a fake clock
- **WHEN** the heartbeat check runs
- **THEN** it returns one person alert naming the host and the heartbeat's age

### Requirement: `coding-loop/FR-1957` - every active unit makes progress and every held resource has a lease

A loop, run or answer unit SHALL be an alert when its restart count rose by 3 or more in 15 minutes or when it wrote no progress line for 30 minutes. The checker SHALL heal it at most twice per incident by stopping it, rebuilding the app's build when the last failure names a module that is not available, and starting it. The transient unit of one run or answer (`lagrange-loop-<run8>`, `lagrange-loop-run-<id>`, `lagrange-run-*`, `lagrange-answer-*`) holds an open task: the checker SHALL NOT stop it, SHALL NOT count its silence as stuck, since an agent turn writes no journal line for as long as it runs, and SHALL raise a rising restart count as an alert with no heal; the watch ends such a unit once it is dead or silent with no agent process (`coding-loop/FR-1963`). Every lock, claim and check-host seat SHALL carry a lease that progress renews, and a lease 30 minutes past its renewal SHALL be released with the holder's run parked as `harness`.

#### Scenario: a crash loop the failed list cannot see is healed twice, then escalated {#coding-loop/FR-1957/S1}
- **GIVEN** collector files that show a unit `active` with NRestarts 12 now and 3 fifteen minutes ago, a last failure "module Resher.Extensions.Expr.CustomEq is not available", and a fake systemctl and build runner
- **WHEN** the checker runs three times as the count keeps rising
- **THEN** the first two runs stop, rebuild and start the unit once each, and the third raises a person alert and runs no heal

#### Scenario: a run's unit is never stopped, a watch's unit still heals {#coding-loop/FR-1957/S3}
- **GIVEN** collector files with a run unit `lagrange-loop-0652844d.service` silent for 38 minutes, an answer unit silent for 160 minutes, a run unit whose restarts rose by 4, and the watch unit `lagrange-loop-resher.service` silent for 31 minutes
- **WHEN** the checker runs
- **THEN** no run or answer unit is stopped and the silent ones raise nothing, the rising run unit raises an alert with no heal, and the watch unit is stopped and started

#### Scenario: a lock held by a run with no progress is released {#coding-loop/FR-1957/S2}
- **GIVEN** the migration lock held by a run whose newest event is 31 minutes old
- **WHEN** the checker runs
- **THEN** the lock is free, the run is `waiting` with kind `harness`, and one `lease:expired` event names both

### Requirement: `coding-loop/FR-1958` - every hold has an owner and a deadline

Every hold SHALL record who placed it, a time until which it holds, and the name of its lift check. The checker SHALL lift a machine hold whose check passes and SHALL raise `hold:overdue` to the holder of a hold past its time. The `park_ceiling` ratio SHALL open one fix item per stream and SHALL NOT place a hold.

#### Scenario: an environment-caused hold lifts when the environment is well {#coding-loop/FR-1958/S1}
- **GIVEN** a machine hold with the check `disk_floor` and a fake disk check that now passes
- **WHEN** the checker runs
- **THEN** the hold is lifted with a `lifted` event naming the check

#### Scenario: a person hold past its deadline asks its owner {#coding-loop/FR-1958/S2}
- **GIVEN** a staging pause by `orchestrator` whose time passed 1 minute ago
- **WHEN** the checker runs
- **THEN** one `hold:overdue` item for `orchestrator` names the hold and it is not lifted

#### Scenario: the park ratio opens a fix item, not a hold {#coding-loop/FR-1958/S3}
- **GIVEN** a stream whose last 10 tasks hold 4 parks with a park_ceiling of 0.3
- **WHEN** the stream cost is judged
- **THEN** no `stream:` hold exists and one fix item names the stream and its ratio

### Requirement: `coding-loop/FR-1959` - main is green on the full suite within 60 minutes of a landing

When the green ref of a repository is not its main tip and no full prove of the tip younger than 60 minutes runs, the checker SHALL raise `main:unproven`; when the prove of the tip is red it SHALL raise `main:red`, stop landings on that repository and open one fix item for the landing's owner.

#### Scenario: an unproven main past its bound is an alert {#coding-loop/FR-1959/S1}
- **GIVEN** a main tip landed 61 minutes ago, a green ref on its parent and no prove running
- **WHEN** the checker runs
- **THEN** one `main:unproven` alert names the repository and the tip

#### Scenario: a red main stops landings {#coding-loop/FR-1959/S2}
- **GIVEN** a red full prove of the main tip
- **WHEN** the checker runs
- **THEN** the repository's landing hold exists with its owner and time, and one fix item names the tip and the failed step

### Requirement: `coding-loop/FR-1960` - capacity, delivery, disk, asks and sessions stay within their bounds

The checker SHALL raise an alert and run its heal when:

- runnable approved work waits for 15 minutes while two or more check-host seats or any loop slot are free;
- a build or test runs on the agents host;
- a deployed pin differs from main 2 hours after a landing;
- free disk on a loop or check host is under 12 %;
- an ask is older than 4 hours, or its run ended over 1 hour ago;
- a recorded session stopped by a limit, a sign-in or a crash has not resumed 10 minutes after its reset, or 10 minutes after another account had room.

#### Scenario: free seats with runnable work start it {#coding-loop/FR-1960/S1}
- **GIVEN** one runnable approved change, 3 free check-host seats for 16 minutes and a fake starter
- **WHEN** the checker runs
- **THEN** the starter is called once for the change and one `idle:178` event is recorded

#### Scenario: an ask whose run ended is closed {#coding-loop/FR-1960/S2}
- **GIVEN** an ask item whose loop ended `stopped` 61 minutes ago
- **WHEN** the checker runs
- **THEN** the item is closed with a notice that names the ended loop

#### Scenario: a stopped lane session past its bound is an alert {#coding-loop/FR-1960/S3}
- **GIVEN** a recorded lane session whose log ended on a limit line with a reset 11 minutes ago and no resume marker
- **WHEN** the checker runs
- **THEN** one `session:stopped` alert names the session and its account

### Requirement: `coding-loop/FR-1961` - fault drills prove the heals, and the weekly vitals state the lane-retirement condition

`mix lagrange.loop drill FAULT --copy DIR` SHALL refuse unless the copy's profile names its own user and a database other than the live loops'. It SHALL inject the named fault, and SHALL record the injection, detection and heal times against the fault's bound. `mix lagrange.loop vitals --week` SHALL print:

- the 178 idle share, the 130 overload share and the loop idle share;
- MTTD, MTTR and the share of incidents healed without a person;
- tasks closed per day and hand acts;
- each clause of the lane-retirement condition with its measured value.

#### Scenario: a drill against a live loop is refused {#coding-loop/FR-1961/S1}
- **GIVEN** a copy profile whose database is the live Lagrange loop's
- **WHEN** `drill build_deleted` runs
- **THEN** it exits non-zero naming the database and injects nothing

#### Scenario: a drill past its bound is red {#coding-loop/FR-1961/S2}
- **GIVEN** a fake copy where the fault `build_deleted` is detected after 7 minutes against a bound of 5
- **WHEN** the drill records its times
- **THEN** its verdict is red and names the bound and the measured minutes

#### Scenario: the vitals print each retirement clause {#coding-loop/FR-1961/S3}
- **GIVEN** a week of fake events with one bridge run and 95 % of incidents healed without a person
- **WHEN** `vitals --week` runs
- **THEN** the output names the clause "no bridge script ran" as not met with the count 1, and the clause "90 % healed without a person" as met with 95 %

### Requirement: `coding-loop/FR-1944` - only a coder's park counts toward a stream's park share

The stream breaker (`coding-loop/FR-031`) SHALL count in its window only converged tasks and the parks a coder caused. A harness fault, and a verdict whose run kind is other than `agent`, whose data names `environment`, `blocked_kind` or `hold`, whose verdict is `held`, or whose ask is the runner's `the base ...` or `the machine ...` ask, SHALL leave the window and its size.

#### Scenario: machine parks never count {#coding-loop/FR-1944/S1}
- **GIVEN** a stream with 6 converged tasks, a harness fault and six machine or wait parks
- **WHEN** the watch ticks
- **THEN** the stream is not held, no fix item is opened, and its change starts

#### Scenario: four coder parks of ten open a fix item {#coding-loop/FR-1944/S2}
- **GIVEN** a stream with 6 converged tasks, a harness fault and 4 coder parks
- **WHEN** the watch ticks
- **THEN** the stream is not held, its change starts, and one fix item `stream:park:<name>` names 0.4 of its last 10 tasks

## MODIFIED Requirements

### Requirement: `coding-loop/FR-031` — a stream that spends without converging is paused

Over the last `cost_window` (default 10) tasks of a stream that converged or that a coder parked (`coding-loop/FR-1944`), the loop SHALL pause the stream when the median tokens per converged task exceeds `cost_ceiling`. When the share of parked tasks exceeds `park_ceiling` (default 0.3), the loop SHALL open one fix item `stream:park:<name>` naming the share and its ceiling (`coding-loop/FR-1958`), SHALL place no hold and SHALL keep starting every change of the stream. A change with no `stream:` SHALL be a stream of its own. `cost_ceiling` SHALL have no default; unset, only the parked share is read. A paused stream SHALL be held (`coding-loop/FR-011`) naming the number and its ceiling, the watch SHALL start nothing in it, and only a person's `resume --stream NAME` SHALL lift it.

#### Scenario: an expensive stream {#coding-loop/FR-031/S1}
- **GIVEN** `cost_ceiling: 400000` and a stream whose last ten converged tasks have a median of 520000 tokens
- **WHEN** the watch reads the base
- **THEN** the stream is held naming 520000 and 400000, and other streams still start

#### Scenario: a stream that parks {#coding-loop/FR-031/S2}
- **GIVEN** a stream whose last ten tasks hold four that a coder parked
- **WHEN** the watch reads the base
- **THEN** no hold is placed, one fix item `stream:park:<name>` names 0.4 and 0.3, and the stream's changes still start

#### Scenario: no ceiling {#coding-loop/FR-031/S3}
- **GIVEN** no `cost_ceiling` and a change with no `stream:` whose last ten converged tasks used 900000 tokens each
- **WHEN** the watch reads the base
- **THEN** nothing is held

## REMOVED Requirements

### Requirement: `coding-loop/FR-1944` - only a coder's park holds a stream

**Reason**: no park holds a stream any more (`coding-loop/FR-1958`). The id stays, with a new title and new scenario titles.
**Migration**: `coding-loop/FR-1944` under ADDED.
