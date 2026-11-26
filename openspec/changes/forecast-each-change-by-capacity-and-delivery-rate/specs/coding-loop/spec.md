## ADDED Requirements

### Requirement: `coding-loop/FR-934` - each change gets a forecast start and end from capacity and delivery rate

The loop SHALL forecast, per repository, the approved and in-progress
changes by list scheduling over days. It SHALL place in-progress changes
first, then take changes in the watch's start order and start each on the
first day that every dependency has ended and its stream has a free slot.
A stream's slots SHALL be its configured `forecast: [wip:]`, else its
measured concurrency (`verification/FR-1419`), at least 1, and the slots
of all streams SHALL NOT exceed the repository's turn limit. A started
change SHALL last its open tasks divided by its stream's median weekly
rate per slot; its late end SHALL come from the same placement with the
20th-percentile rate. A `thin` stream SHALL use the repository's rate.
Each change SHALL get its start, end, late end, dependency rung and rank.
Each stream, the repository and each `milestone:` SHALL get the end and
late end of their last change, and the chain that sets the repository's
end SHALL be marked critical.

#### Scenario: a stream runs no more than its slots {#coding-loop/FR-934/S1}
- **GIVEN** stream `gates` with 2 slots and a median rate of 28 tasks a week, and approved changes `a` (8 open tasks), `b` (4) and `c` (4) with no dependencies in that start order
- **WHEN** the forecast runs on day 0
- **THEN** `a` runs day 0 to day 4, `b` day 0 to day 2, and `c` starts on day 2 and ends on day 4

#### Scenario: dependencies come first {#coding-loop/FR-934/S2}
- **GIVEN** the changes of S1 and change `d` (2 open tasks) first in start order, depending on `a`
- **WHEN** the forecast runs
- **THEN** `d` starts on day 4, when `a` ends, though a slot is free earlier, and `d` is on rung 1

#### Scenario: the late end uses the low rate {#coding-loop/FR-934/S3}
- **GIVEN** the changes of S1 and a 20th-percentile rate of 14 tasks a week
- **WHEN** the forecast runs
- **THEN** `a` has a late end on day 8 and the stream `gates` a late end on day 8

#### Scenario: the critical chain and a milestone {#coding-loop/FR-934/S4}
- **GIVEN** the changes of S2, with `d` carrying `milestone: m1`
- **WHEN** the forecast runs
- **THEN** `a` and `d` are marked critical and milestone `m1` ends on day 5

### Requirement: `coding-loop/FR-935` - a change the forecast cannot place is named with its reason, never placed at now

The forecast SHALL leave unplaced, with a reason, a draft change
(`draft`), a change in a dependency cycle (`cycle`), a change naming a
dependency that is no change and no archived change (`unknown_dependency`,
with the name), a change with no tasks (`no_tasks`), a change whose stream
and repository counted no landed task in the window (`no_rate`), and a
change depending on an unplaced one (`after_unplaced`). A change under a
change, stream or limit hold SHALL be placed and marked `held` with the
hold's target; an `all` hold SHALL mark the whole forecast `held` with its
since time.

#### Scenario: an unknown dependency is named {#coding-loop/FR-935/S1}
- **GIVEN** approved change `e` depending on `151`, which names no change
- **WHEN** the forecast runs
- **THEN** `e` has no start, its reason is `unknown_dependency 151`, and a change depending on `e` reads `after_unplaced`

#### Scenario: no rate leaves the change unplaced {#coding-loop/FR-935/S2}
- **GIVEN** a repository with no landed task in the window and an approved change with 5 open tasks
- **WHEN** the forecast runs
- **THEN** the change reads `no_rate` and has no start and no end

#### Scenario: a held change is still planned {#coding-loop/FR-935/S3}
- **GIVEN** change `a` of S1 under hold `change:a` and an `all` hold since 2026-11-25T13:00Z
- **WHEN** the forecast runs
- **THEN** `a` keeps its start and end, is marked held by `change:a`, and the forecast is marked held since 2026-11-25T13:00Z

### Requirement: `coding-loop/FR-936` - the reporter sends the forecast and the command prints it

The state reporter SHALL add `priority`, `stream`, `milestone` and a
`forecast` map (start, end, late end, rung, rank, critical, held, reason)
to each `openspec.change` value, and SHALL report one
`forecast.repo/REPO` subject with the computed time, the base commit, the
window, each stream's rates, slots, open tasks, end and late end, the
repository's end and late end, each milestone's end and late end, the
critical chain, and the count of unplaced changes per reason. It SHALL
recompute the forecast when the base commit changes or the last one is an
hour old, keep it in `.git/gatehouse/forecast.json`, and on a failed
computation keep reporting the last one with its time.
`mix lagrange.loop forecast [--json]` SHALL print the same forecast and
change no state.

#### Scenario: the change value carries its forecast {#coding-loop/FR-936/S1}
- **GIVEN** a loop checkout with the changes of S1 and a forecast file
- **WHEN** the reporter writes its state
- **THEN** `openspec.change/lagrange/c` carries stream `gates`, its priority and a forecast with start on day 2, end on day 4 and rung 0, and `forecast.repo/lagrange` names the base commit and the stream end

#### Scenario: no recomputation within the hour {#coding-loop/FR-936/S2}
- **GIVEN** a forecast computed 20 minutes ago on the current base commit
- **WHEN** the reporter runs
- **THEN** it reports from the file without computing; after the base commit changes it computes again

#### Scenario: the command prints without writing {#coding-loop/FR-936/S3}
- **GIVEN** a loop checkout with a forecast file
- **WHEN** `mix lagrange.loop forecast --json` runs
- **THEN** it prints the forecast and the checkout's files and loop store are unchanged
