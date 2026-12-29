## ADDED Requirements

### Requirement: `coding-loop/FR-10294` - a stop names its unready prerequisite in `waits_on` and holds on it

The closing note's schema SHALL offer a `waits_on` field: an earlier task of the change (`6.1`), a task of another change (`CHANGE#6.1`) or another change's name. A note with no `blocked` object that sets `waits_on` SHALL be read as the wait `waits_on_task` (a task id) or `waits_on_change` (a change) and held as `coding-loop/FR-779` holds that wait: no ask, the hold `after:ID`, `after:CHANGE ID` or `change:NAME`, lifted only once the task is committed on the base or the change landed. A `blocked` object SHALL win over `waits_on`.

#### Scenario: a stop waiting on an earlier task starts no run until the task is on the base {#coding-loop/FR-10294/S1}
- **GIVEN** task 2.1 of change `c` whose turn ends with `waits_on: "1.1"` and no commit of task 1.1 on the base
- **WHEN** the loop runs `c` again on the same base, then after task 1.1 is committed on the base
- **THEN** the run is held on `after:1.1` with no ask, the second run sends no turn, and the third converges task 2.1

#### Scenario: waits_on reads its three forms {#coding-loop/FR-10294/S2}
- **GIVEN** notes with `waits_on` `6.1`, `151#1.5`, `enter-opening-balances` and a blank one
- **WHEN** the runner reads them
- **THEN** they hold on `after:6.1`, `after:151 1.5` and `change:enter-opening-balances`, the blank one is no wait, and a `blocked` object set beside `waits_on` is read instead

### Requirement: `coding-loop/FR-10295` - a second stop with no edit on unchanged base content holds the run

When a turn stops with no edit and no wait, and the task's previous stop also made no edit on the same base content (the content of the files the task names at the base, or the base's whole tree when it names none), the runner SHALL hold the run on `base:DIGEST PATH...` with no ask instead of parking it on an ask, and the hold SHALL lift only once that content at the base differs.

#### Scenario: two stops with no edit hold until a named file changes {#coding-loop/FR-10295/S1}
- **GIVEN** task 1.1 naming `lib/a.ex`, whose turn stops with no edit, and whose resumed turn stops again with no edit on the same base
- **WHEN** the loop runs again on the same base, the base then changes `lib/other.ex`, then `lib/a.ex`
- **THEN** the second stop holds the run on `base:… lib/a.ex` with no ask, the run sends no turn, the hold stays after the change to `lib/other.ex` and lifts after the change to `lib/a.ex`

### Requirement: `coding-loop/FR-10296` - status counts the held runs per prerequisite

`status` SHALL print the runs held on a wait under one line per prerequisite, naming it (`task CHANGE#ID ticked on the base`, `change NAME landed`, `the base changes PATH...`), the count of runs it holds and those runs.

#### Scenario: two runs waiting on one change are one line {#coding-loop/FR-10296/S1}
- **GIVEN** task 1.1 of `c` and task 1.1 of `d`, each stopped with `waits_on: "x"`
- **WHEN** `status` prints
- **THEN** it prints one line `change x landed: 2 held (…)` naming both runs

### Requirement: `coding-loop/FR-10297` - the no-edit share is measured per hour and alerted past a quarter

Each clock `vitals` entry SHALL record `no_edit_turns`: the coder turns (reviewer turns aside) of the hour before it and those that made no edit, counted in the database; `mix lagrange.loop metrics --no-edit [--days N] [--json]` SHALL print them per window. At each clock window the vitals pass SHALL keep one item `no_edit_turns` addressed to the orchestrator open while more than 25% of the coder turns of the last 2 h made no edit, and close it otherwise.

#### Scenario: a no-edit share over a quarter opens one item, which closes when it falls {#coding-loop/FR-10297/S1}
- **GIVEN** 1 of 4 coder turns without an edit in the last 2 h, then 2 of 5 with three reviewer turns beside them, then 1 of 7
- **WHEN** the vitals pass runs at each of three hourly windows
- **THEN** no item opens at the first, one orchestrator item names "2 of 5" at the second, it is closed at the third, and the three entries hold 4/1, 1/1 and 6/0 turns and no-edit turns
