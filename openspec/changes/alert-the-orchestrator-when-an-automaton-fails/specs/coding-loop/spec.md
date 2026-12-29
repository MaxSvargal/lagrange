## ADDED Requirements

### Requirement: `coding-loop/FR-1616` - a health pass finds every automaton that stopped working

`mix lagrange.loop health [--log PATH] [--units DIR]` SHALL run one pass of these
checks, read-only toward the host, and SHALL give each finding a stable key, a
cause line, the path of its evidence and a suggested act:

- the steward: `steward:failing` when its decision log ends in 5 or more `result`
  rows that `failed`, and `steward:no_success` when no `result` row was `ok` for
  24 hours while it kept acting; an unreadable log is `steward:unread`;
- failed units: one `unit:SCOPE:FAMILY` per scope (`system` or a loop account)
  and unit family, where a transient unit's run suffix (`lagrange-answer-41b6b63d`,
  or the `run-r…` name systemd-run gives) folds into its family, read from the collector's `failed-SCOPE.txt` in DIR;
  a scope the collector could not read is `health:unread:SCOPE`, and a DIR with
  no file newer than 600 s is `health:units`;
- a watch whose last recorded tick is older than 3 of its periods,
  `watch:ROOT`; each watch tick records its time and interval in the loop
  database;
- runs waiting on an unanswered ask for 30 minutes or longer, aged from their
  newest `waiting` verdict, one `asks:ROOT` per repository root;
- a lagrange timer whose last trigger is older than 2 of its periods (its
  `OnUnitActiveSec`, else the span from its last to its next calendar
  elapse), `timer:SCOPE:ID`, read from the collector's `timers-SCOPE.txt`;
  a timer in the substate `running` is one whose pass still runs, and its
  finding SHALL say so and ask for no restart.

#### Scenario: a failing steward is a streak and a drought {#coding-loop/FR-1616/S1}
- **GIVEN** a decision log whose last 6 `result` rows failed with `no model runner for the steward on this host` and whose last `ok` row is 26 hours old
- **WHEN** the health pass runs
- **THEN** it finds `steward:failing`, naming 6 results and the last reason, and `steward:no_success`, both with the log as evidence; a log ending in `ok`, or in 4 failures, gives neither

#### Scenario: failed units fold by scope and family {#coding-loop/FR-1616/S2}
- **GIVEN** a units directory where `system` has `lagrange-scratch@dev1.service` failed and `dev1` has two failed `lagrange-answer-*` units and one `lagrange-decide-*` unit, and `dev2` has two failed `run-r….scope` units
- **WHEN** the health pass runs
- **THEN** it finds exactly `unit:system:lagrange-scratch@dev1.service`, `unit:dev1:lagrange-answer` (2 failed units), `unit:dev1:lagrange-decide` and `unit:dev2:run`, each naming `reset-failed`; a directory last written 11 minutes ago is `health:units`

#### Scenario: a stale watch tick {#coding-loop/FR-1616/S3}
- **GIVEN** a watch of ROOT that recorded a tick with an interval of 60 s at 09:00
- **WHEN** the health pass runs at 09:02 and at 09:04
- **THEN** the first finds nothing and the second finds `watch:ROOT`, over 3 periods of 60 s

#### Scenario: a long ask {#coding-loop/FR-1616/S4}
- **GIVEN** two runs of ROOT parked on an ask with no answer
- **WHEN** the health pass runs 29 and 31 minutes later
- **THEN** the first finds nothing and the second finds one `asks:ROOT` naming 2 runs

#### Scenario: a missed timer {#coding-loop/FR-1616/S5}
- **GIVEN** `timers-system.txt` holding `lagrange-steward.timer` with `OnUnitActiveUSec=5min` last triggered at 09:00, and a daily calendar timer last triggered at 05:00
- **WHEN** the health pass runs at 09:09 and at 09:11
- **THEN** the first finds nothing and the second finds only `timer:system:lagrange-steward.timer`, over 2 periods of 300 s

#### Scenario: a timer whose pass still runs {#coding-loop/FR-1616/S6}
- **GIVEN** `lagrange-steward.timer` with `OnUnitActiveUSec=5min`, last triggered at 09:00, in the substate `running`
- **WHEN** the health pass runs at 09:11
- **THEN** the finding `timer:system:lagrange-steward.timer` says the pass started at 09:00 still runs, slower than its period, and asks for the journal, not a restart

### Requirement: `coding-loop/FR-1617` - each finding is one alert item for the orchestrator until its check passes

Each finding of `coding-loop/FR-1616` SHALL be one open inbox item of kind
`alert`, addressed to the orchestrator, keyed `alert:KEY`, kept under the name
of the repository the pass runs in, so every checkout of that repository lists
it. A new key SHALL run the product's `on_wait` command once; a finding still
present SHALL keep its item and update its reason. A key the next pass does not
find SHALL close its item and record one `resolved` event naming the key.
`mix lagrange.loop status` SHALL print the open alerts before everything else,
and `mix lagrange.loop inbox --wait SECONDS` SHALL block until an item addressed
to the orchestrator opens that was not open at the call, print it and return,
or say that none opened when SECONDS end.

#### Scenario: one alert, sent once, seen from the repository {#coding-loop/FR-1617/S1}
- **GIVEN** a steward log ending in 5 failed results and an `on_wait` command that appends its input to a file
- **WHEN** the health pass runs twice
- **THEN** the first pass opens `alert:steward:failing` for the orchestrator with the log as evidence and its act in the reason, the second opens nothing, and the file holds one input of kind `alert`

#### Scenario: a passing check resolves its alert {#coding-loop/FR-1617/S2}
- **GIVEN** the open alert of S1
- **WHEN** the steward's log gains an `ok` result and the pass runs again
- **THEN** the item is closed and one `resolved` event names `alert:steward:failing`

#### Scenario: status starts with the alerts {#coding-loop/FR-1617/S3}
- **GIVEN** the open alert of S1
- **WHEN** `status` reports
- **THEN** its first line is `Alerts (1 open):` followed by the alert's key

#### Scenario: inbox --wait wakes on a new alert {#coding-loop/FR-1617/S4}
- **GIVEN** no open item
- **WHEN** the wait runs for 1 s, and again for 5 s while a pass opens an alert after 0.2 s
- **THEN** the first returns nothing and the second returns the new alert before its end
