## ADDED Requirements

### Requirement: `verification/FR-1151` - the untouched changes are counted against a ceiling that only falls

`mix gatehouse.openspec.backlog` SHALL print the number of open changes,
the number of untouched changes, the number of changes with every task
ticked, the ceiling, and for each change with every task ticked the
reasons `Gatehouse.OpenSpec.ArchiveReady` gives for it not being archived
(none when it can be). An open change is a folder of `openspec/changes/`
other than `archive/`. It is untouched when its `tasks.md` holds no ticked
task or it has no `tasks.md`, whatever its status. The ceiling SHALL be
the number in `ops/baselines/untouched_changes.ceiling`, a scalar
ceiling, absent meaning none. `--write` SHALL create the file with the
count and the row ending `# change: limit-open-changes-and-reserve-a-hardening-share`
when it is absent, SHALL lower it to the count when the count is lower,
and SHALL leave it when the count is not lower; it SHALL never raise it. A
count above the ceiling SHALL be reported by `mix gatehouse.limits` and
SHALL NOT fail a gate (`testing/FR-059`). The command SHALL exit 0.

#### Scenario: the counts {#verification/FR-1151/S1}
- **GIVEN** a fixture tree with a draft with no `tasks.md`, an approved change with one ticked and one open task, an approved change with no ticked task, a change with every task ticked, and an archived change with no ticked task
- **WHEN** `mix gatehouse.openspec.backlog` runs
- **THEN** it prints 4 open, 2 untouched and 1 with every task ticked, and names the reasons the ticked one cannot be archived, or none

#### Scenario: write creates and only lowers {#verification/FR-1151/S2}
- **GIVEN** a fixture tree with 5 untouched changes and no ceiling file
- **WHEN** `--write` runs, 2 of the 5 gain a ticked task and `--write` runs, and a new draft takes the count to 4 and `--write` runs
- **THEN** the file holds 5 with the change tail after the first run, 3 after the second, and 3 after the third

#### Scenario: a raise needs its change {#verification/FR-1151/S3}
- **GIVEN** a base whose ceiling file holds 3 and a diff that sets it to 5 with no change tail, then with `# change: some-change`
- **WHEN** the bookkeeping raise check runs on each
- **THEN** the first is reported as a raise with no change named and the second passes

#### Scenario: over the ceiling reports {#verification/FR-1151/S4}
- **GIVEN** a ceiling of 3 and 5 untouched changes
- **WHEN** `mix gatehouse.limits` runs and `mix precommit` reaches its limit steps
- **THEN** the first lists the ceiling as 5 over 3 with its owner, and no step fails for it

### Requirement: `verification/FR-1152` - a change's lane kind is feature or hardening

A change's metadata MAY hold `lane_kind: feature` or `lane_kind:
hardening`; an absent key SHALL read as `feature`. The status check
(`verification/FR-1012`) SHALL report a change whose `lane_kind` is any
other value, naming the change and the value. Roadmap rows and `mix
gatehouse.openspec.roadmap` SHALL carry the lane kind and the number of
ticked tasks. `mix gatehouse.openspec.approve` SHALL print the lane kind
of the change it approves. Hardening names work on complexity, test
speed, flakes, archive and the false positives of the gates; the check
SHALL NOT judge whether a change fits.

#### Scenario: the values {#verification/FR-1152/S1}
- **GIVEN** changes with `lane_kind: feature`, `lane_kind: hardening` and no key
- **WHEN** the status check runs and the roadmap is built
- **THEN** the check reports nothing, and the rows read `feature`, `hardening` and `feature`

#### Scenario: an unknown value {#verification/FR-1152/S2}
- **GIVEN** a change with `lane_kind: chore`
- **WHEN** the status check runs
- **THEN** it reports one finding naming the change and `chore`

#### Scenario: approval names the kind {#verification/FR-1152/S3}
- **GIVEN** a draft with `lane_kind: hardening`
- **WHEN** `mix gatehouse.openspec.approve CHANGE --check` runs
- **THEN** its output names `lane_kind: hardening`

### Requirement: `verification/FR-1153` - the weekly report shows the backlog and the lane mix

`mix gatehouse.metrics` (`verification/FR-1134`) SHALL print a backlog
block after its tables: the open changes, the untouched changes with the
ceiling and `ok` or `MISSED`, the changes with every task ticked and not
archived, the packages with a complexity row exceeded (distinct packages
`mix gatehouse.limits` lists), and for the week the lanes started by kind
with the hardening share started beside the configured share. Each figure
SHALL carry its values for the four weeks ending with the report week,
read from the `metrics_week` events of those weeks, and `n/a` for a week
that holds none. A share over fewer than 5 lane starts SHALL print the
start count and no ratio. The `metrics_week` event SHALL hold the block's
figures. The block SHALL NOT change the command's exit status.

#### Scenario: the block {#verification/FR-1153/S1}
- **GIVEN** a fixture repository with 12 open changes, 5 untouched against a ceiling of 4, 2 with every task ticked and 3 packages over a complexity row, and a week with 9 lane starts, 2 of them hardening, against a share of `{1, 3}`
- **WHEN** `mix gatehouse.metrics` runs
- **THEN** the block prints 12, 5 with `MISSED`, 2, 3, and 9 starts with a hardening share of 22% against 33%, and the command exits 0

#### Scenario: the trend {#verification/FR-1153/S2}
- **GIVEN** `metrics_week` events for the three earlier weeks holding 8, 7 and 6 untouched changes, and 5 untouched now
- **WHEN** the report prints
- **THEN** the untouched row reads 8, 7, 6, 5 oldest first, and a week with no event reads `n/a`

#### Scenario: a thin week {#verification/FR-1153/S3}
- **GIVEN** a week with 3 lane starts
- **WHEN** the report prints
- **THEN** the lane row reads `3 starts` and no share, and the event for the week holds the 3 and no ratio
