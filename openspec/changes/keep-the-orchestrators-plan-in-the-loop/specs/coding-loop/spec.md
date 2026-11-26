## ADDED Requirements

### Requirement: `coding-loop/FR-876` - a plan item is a loop record that names its start

`mix lagrange.loop plan add ID --due TIME` with exactly one of
`--starts CHANGE`, `--lane NAME` or `--bridge TEXT` SHALL write the `plan`
ledger entry `ID` with the due time and the target in its data, under the
person, surface and session that wrote it. `plan done ID` SHALL move it to
`done`, and `plan list` SHALL print each open item with its due time, its
target and its state (`waiting`, `started`, `overdue` or `escalated`).
`plan add` SHALL be refused, naming the fix, when `--due` is missing or
not an ISO 8601 time, when it names no target or more than one, when
`--starts` names no change on the base whose status is `approved` or
`in-progress`, when `--lane` is not a lane name, or when `--bridge` is
empty. A due time in the past SHALL be accepted.

#### Scenario: an item names its change {#coding-loop/FR-876/S1}
- **GIVEN** an approved change `alpha-change` on the base
- **WHEN** `mix lagrange.loop plan add p1 --due 2026-11-25T01:00:00Z --starts alpha-change` runs and then `plan list`
- **THEN** the ledger holds the plan entry `p1` with due `2026-11-25T01:00:00Z` and target `change:alpha-change`, and `plan list` prints it as `waiting`

#### Scenario: an item that names no start is refused {#coding-loop/FR-876/S2}
- **GIVEN** no change named `missing-change` on the base
- **WHEN** `plan add p2 --due 2026-11-25T01:00:00Z` runs, and then `plan add p3 --due 2026-11-25T01:00:00Z --starts missing-change`
- **THEN** both exit non-zero, the first naming `--starts`, `--lane` and `--bridge`, the second naming `missing-change`, and the ledger holds neither entry

### Requirement: `coding-loop/FR-877` - the watch raises a plan item missed at its due time

At the first tick at or after an open plan item's due time, the watch
SHALL open the inbox item keyed `plan:ID`, addressed to the orchestrator,
naming the target and the minutes late, when the item is not started: a
`change:` item has no claim and no live loop on its change, a `lane:` item
has no `lane` ledger entry of its name, and no item is `done`. It SHALL
record one `plan_missed` event per item. The first tick that finds the
item started or done SHALL record one `plan_started` event with the time
and SHALL close the `plan:ID` inbox item. A restarted watch SHALL open no
second item and record no second event for the same plan item.

#### Scenario: a due lane with no start is raised {#coding-loop/FR-877/S1}
- **GIVEN** a plan item `p1 --lane lane-a` due one minute ago and no `lane` ledger entry `lane-a`
- **WHEN** the watch ticks twice
- **THEN** one open inbox item `plan:p1` is addressed to the orchestrator and names `lane-a`, and one `plan_missed` event names `p1`

#### Scenario: a claimed change closes its item {#coding-loop/FR-877/S2}
- **GIVEN** the open inbox item `plan:p2` of a plan item `--starts alpha-change` past due
- **WHEN** a claim on `alpha-change` is taken and the watch ticks
- **THEN** the item `plan:p2` is closed and one `plan_started` event names `p2`

#### Scenario: an item not yet due is not raised {#coding-loop/FR-877/S3}
- **GIVEN** a plan item `p3 --bridge "rotate the key"` due in ten minutes
- **WHEN** the watch ticks
- **THEN** no inbox item `plan:p3` is open and no `plan_missed` event names it

### Requirement: `coding-loop/FR-878` - a plan item late past its window reaches the person

When a plan item stays not started `plan: [escalate_minutes:]` minutes
(default 60) after its due time, the watch SHALL readdress its inbox item
to the person, send it once through `on_wait` and through the command
`LAGRANGE_REACT_ALERT` names when set, and record one `plan_escalated`
event per item. With neither channel set it SHALL record `alert_unrouted`
once for the item, and `status` SHALL print a `warning:` line naming it.

#### Scenario: a late item is sent to the person once {#coding-loop/FR-878/S1}
- **GIVEN** a plan item `p1 --bridge "rotate the key"` due 61 minutes ago, `escalate_minutes` 60 and `on_wait` set to a command that records its input
- **WHEN** the watch ticks twice
- **THEN** the command ran once with `p1` and `rotate the key`, the inbox item `plan:p1` is addressed to the person, and one `plan_escalated` event names `p1`

#### Scenario: a host with no channel says so {#coding-loop/FR-878/S2}
- **GIVEN** a plan item due 61 minutes ago, `on_wait` unset and `LAGRANGE_REACT_ALERT` unset
- **WHEN** the watch ticks and `mix lagrange.loop status` runs
- **THEN** one `alert_unrouted` event names the item and `status` prints a `warning:` line naming it

### Requirement: `coding-loop/FR-879` - status, the brief and the console show overdue plan items

`mix lagrange.loop status` SHALL print one `warning: plan ID overdue N min`
line per overdue plan item with its target. The brief's plan part SHALL
list overdue items first with their minutes late. The state reporter SHALL
write a `loop.plan/ID` subject per open plan item with its due time,
target, state and addressee, and the console's Waiting page SHALL list it
with the command `mix lagrange.loop plan done ID`.

#### Scenario: an overdue item is shown everywhere {#coding-loop/FR-879/S1}
- **GIVEN** a plan item `p1 --starts alpha-change` due 30 minutes ago and not started, and a plan item `p2` due tomorrow
- **WHEN** `status` and `brief` run and the state reporter reports
- **THEN** `status` prints `warning: plan p1 overdue 30 min (change:alpha-change)` and nothing for `p2`, the brief's plan part lists `p1` before `p2`, and a `loop.plan/p1` state event carries state `overdue`

#### Scenario: the console lists a plan subject {#coding-loop/FR-879/S2}
- **GIVEN** a `loop.plan/p1` state row with state `overdue` and addressee `orchestrator`
- **WHEN** the Waiting page renders with the kind filter `plan`
- **THEN** the row shows `p1`, its age past due and the command `mix lagrange.loop plan done p1`

### Requirement: `coding-loop/FR-880` - plan items started on time are a weekly figure

`mix lagrange.loop metrics --weeks N` SHALL show per ISO week, by due
time, the plan items due, the ones started or done by their due time, that
share, and the count escalated, and SHALL mark with `!` a week whose share
is under 95% or whose escalated count is over 0. `--json` SHALL carry the
same fields.

#### Scenario: a week with a missed item misses the target {#coding-loop/FR-880/S1}
- **GIVEN** in one ISO week four plan items due, three started before their due time and one started 9 hours late after an escalation
- **WHEN** `mix lagrange.loop metrics --weeks 1` runs
- **THEN** the week shows plan due 4, on time 3, share 75% with `!`, and escalated 1 with `!`
