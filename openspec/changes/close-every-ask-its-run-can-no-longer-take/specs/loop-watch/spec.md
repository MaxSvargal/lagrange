## ADDED Requirements

### Requirement: `coding-loop/FR-738` - a waiting run whose task is done on main is withdrawn

At each tick, and in `status` and `inbox`, the loop SHALL read the
task files of the change as they stand on the mirror's `main`, not the
checkout, and SHALL withdraw a waiting run whose task is ticked there,
or whose change is archived there, with the reason `done on main at
SHA`, the short sha of `main` it read. It SHALL close the run's ask
item. When `main` cannot be read, it SHALL withdraw nothing and log
the cause once per tick.

#### Scenario: a task ticked on main {#coding-loop/FR-738/S1}
- **GIVEN** a waiting run on task 2.1 of change `140`, a mirror whose `main` ticks 2.1, and a checkout that does not yet
- **WHEN** the watch ticks
- **THEN** the run is withdrawn with `done on main at <sha>` and the inbox lists no ask for it

#### Scenario: a change archived on main {#coding-loop/FR-738/S2}
- **GIVEN** a waiting run of a change that is archived on `main`
- **WHEN** `status` runs
- **THEN** the run is withdrawn and its ask reads `withdrawn: done on main at <sha>`

#### Scenario: an open task keeps its run {#coding-loop/FR-738/S3}
- **GIVEN** a waiting run whose task is open on `main`
- **WHEN** the watch ticks
- **THEN** the run stays waiting

### Requirement: `coding-loop/FR-739` - one run is withdrawn by command, and a stopped loop's runs by the stop

`mix lagrange.loop withdraw RUN [--reason TEXT]` SHALL withdraw the
waiting run whose id starts with `RUN`, as `Inbox.withdraw_run/3`
does, with the reason given or `withdrawn by command`, close its ask
item and print the run and the reason. It SHALL refuse a prefix that
names no waiting run or more than one, naming the runs it matched.
When a loop ends `stopped`, its waiting runs SHALL be withdrawn with
the reason `loop stopped`, and starting the loop again SHALL pick
their tasks afresh.

#### Scenario: a run withdrawn by command {#coding-loop/FR-739/S1}
- **GIVEN** a waiting run `3f2a1b07` with an open ask item
- **WHEN** `withdraw 3f2a --reason "landed by hand"` runs
- **THEN** the run reads `failed` with the ask `withdrawn: landed by hand`, the item is closed, and the command exits 0

#### Scenario: an ambiguous or ended prefix is refused {#coding-loop/FR-739/S2}
- **GIVEN** two waiting runs whose ids start with `3f`, and a failed run `9c41d2e0`
- **WHEN** `withdraw 3f` and `withdraw 9c` run
- **THEN** both exit non-zero, the first naming the two runs and the second saying no waiting run matched, and nothing changes

#### Scenario: a stopped loop's waiting runs leave the inbox {#coding-loop/FR-739/S3}
- **GIVEN** a loop with two waiting runs
- **WHEN** `stop --loop ID` ends it
- **THEN** both runs are withdrawn with `loop stopped` and the inbox lists neither ask
