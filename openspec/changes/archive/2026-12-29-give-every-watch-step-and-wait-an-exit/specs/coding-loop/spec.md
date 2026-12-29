## ADDED Requirements

### Requirement: `coding-loop/FR-10324` - every watch tick step runs isolated

The watch SHALL run each tick step so that a raise, throw or exit in it
opens one critical `tick-step:NAME` item naming the step and lets every
other step run. A tick with a failed step or a held tick SHALL NOT stamp
the watch's liveness; a complete tick SHALL close the items of the steps
that passed.

#### Scenario: one step raises alone {#coding-loop/FR-10324/S1}
- **GIVEN** a repository whose clean tick lists its steps
- **WHEN** each step in turn raises
- **THEN** every other step runs, one critical item names the step and the tick is not complete
- **AND** the next clean tick is complete and closes the items

#### Scenario: the whole tick raises {#coding-loop/FR-10324/S2}
- **GIVEN** a repository
- **WHEN** the tick itself raises
- **THEN** the watch returns a decision that starts nothing and one critical item names the tick

### Requirement: `coding-loop/FR-10325` - every health check runs isolated

The health pass SHALL run each check so that a raise in it is one critical
finding `health-check:NAME` naming the check, and every other check SHALL
still run. A pass SHALL NOT close an item a raised check found before: it
stays open until that check runs and no longer finds it. While any check
raised, an item whose finding check is not recorded SHALL stay open too.

#### Scenario: one check raises alone {#coding-loop/FR-10325/S1}
- **GIVEN** a pass whose disk check finds a path under its floor
- **WHEN** each check in turn raises
- **THEN** each gives one finding naming it and the disk finding is still made
- **AND** an item the raised check found before stays open, the same row, until a pass in which that check runs and no longer finds it

### Requirement: `coding-loop/FR-10326` - every hold carries an until

Every hold SHALL have an `until`. A hold placed without one SHALL take the
time its `lifts: "itself at ISO"` names, else a day for a hold that lifts
itself and a week for any other. A limit hold SHALL carry its reset in
`until`, and the limit read SHALL use it, never the `lifts` text. Every hold
the code places SHALL pass an `until` or a `lifts` form a lifter reads.

#### Scenario: holds get bounds {#coding-loop/FR-10326/S1}
- **GIVEN** a limit refusal with a reset, a load hold and a person's pause
- **WHEN** each is placed
- **THEN** the limit hold's until is its reset, the load hold's is a day away and the pause's a week away

#### Scenario: a limit hold with another lifts {#coding-loop/FR-10326/S2}
- **GIVEN** a `limit:` hold whose lifts names no time
- **WHEN** a turn reads the account's limit
- **THEN** the read returns its until and raises nothing

#### Scenario: every placement names an exit {#coding-loop/FR-10326/S3}
- **GIVEN** the loop's source
- **WHEN** each hold placement is read
- **THEN** each passes an until or a lifts form a lifter reads

### Requirement: `coding-loop/FR-10327` - the watch gives every expired hold an exit

Each tick SHALL lift every hold that lifts itself and is past its `until`,
and SHALL keep open one critical `hold-expired:` item for a person for each
other hold of the repository past its `until`, closed once the hold is
lifted or placed again with a later `until`. A hold mirrored from the
`hold:` line of a change's file SHALL raise no such item: it ends when the
line is removed or its lift condition is met, and `status` lists it with
its age. The items open for such holds SHALL close on the next tick.

#### Scenario: expired holds are lifted or escalated {#coding-loop/FR-10327/S1}
- **GIVEN** an expired limit hold, an expired pause and a pause within its bound
- **WHEN** the watch ticks
- **THEN** the limit hold is lifted, the expired pause has one critical person item and the other pause none
- **AND** once the pause is lifted the next tick closes its item

#### Scenario: random sequences end or wait on a person {#coding-loop/FR-10327/S2}
- **GIVEN** a random sequence of limit hits, holds, answers on this host, another host, an old boot or a dead process, crashes and clock moves, each followed by a tick
- **WHEN** the clock passes the largest bound and the watch ticks
- **THEN** every run ended, runs under a live owner or waits on its ask, and every hold is lifted, waits on an open critical person item or is written in a change's file

### Requirement: `coding-loop/FR-10328` - a limit refusal during a delivery is a wait

A usage limit or egress refusal while a recorded answer is delivered SHALL
leave the run waiting with its ask, SHALL keep the decision recorded and
SHALL count toward no delivery try.

#### Scenario: an answer survives a limit window {#coding-loop/FR-10328/S1}
- **GIVEN** a parked run with a recorded answer and a CLI that refuses for egress
- **WHEN** the answer is delivered four times
- **THEN** each delivery is a limit wait, the run waits and the decision is still recorded

### Requirement: `coding-loop/FR-10329` - an answer process is live only where it runs

The reap SHALL count an answer process as live only when it runs on this
host under this boot with its recorded start time, or when it ran on another
host that holds a live key of the loop. Any other running run of an ended
loop SHALL be reaped.

#### Scenario: answered on another host {#coding-loop/FR-10329/S1}
- **GIVEN** a running run of an ended loop answered on a host that holds no key of it
- **WHEN** the watch ticks
- **THEN** the run is reaped back to its ask, the reason naming that host

#### Scenario: answered before a restart {#coding-loop/FR-10329/S2}
- **GIVEN** a running run of an ended loop answered under an earlier boot by a pid that lives now
- **WHEN** the watch ticks
- **THEN** the run is reaped back to its ask
