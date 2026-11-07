## ADDED Requirements

### Requirement: `coding-loop/FR-210` - the watch starts no new feature change while untouched changes are above their ceiling

At each read of the base, the watch SHALL count the untouched changes as
`verification/FR-1151` defines them and compare the count with the
ceiling in `ops/baselines/untouched_changes.ceiling`. While the count is
above the ceiling, the watch SHALL start no change whose `lane_kind` is
`feature` and that has no ticked task, SHALL list each such change as
waiting with the reason `untouched changes: N over ceiling M`, and SHALL
go on starting changes whose `lane_kind` is `hardening` and feature
changes that have a ticked task. Equal counts SHALL NOT hold. When the
ceiling file is absent, or holds no number, the watch SHALL apply no
hold. `mix lagrange.loop run CHANGE` SHALL start the change at any count
and print the count and the ceiling. When a hold leaves no hardening
change startable, the watch SHALL record one item in the person's inbox
(`coding-loop/FR-037`) naming the count, the ceiling and the ways out
(start or approve a hardening change, withdraw or merge drafts, raise the
ceiling with a `# change:` tail), and SHALL clear it when the hold ends.
Each start event SHALL record the change's `lane_kind`.

#### Scenario: above the ceiling {#coding-loop/FR-210/S1}
- **GIVEN** a ceiling of 3, five untouched changes on the base, and approved startable changes F1 (feature) and H1 (hardening) with no open dependency and no lock conflict
- **WHEN** the watch reads the base
- **THEN** it starts H1 and not F1, and `status` lists F1 as waiting with `untouched changes: 5 over ceiling 3`

#### Scenario: a feature already begun {#coding-loop/FR-210/S2}
- **GIVEN** the state of S1 and an approved feature change F2 with one ticked task
- **WHEN** the watch reads the base
- **THEN** it starts F2

#### Scenario: at the ceiling {#coding-loop/FR-210/S3}
- **GIVEN** a ceiling of 5, five untouched changes, and approved feature change F1
- **WHEN** the watch reads the base
- **THEN** it starts F1

#### Scenario: no ceiling file {#coding-loop/FR-210/S4}
- **GIVEN** a base with no `ops/baselines/untouched_changes.ceiling` and 74 untouched changes
- **WHEN** the watch reads the base
- **THEN** it holds no feature change for the count

#### Scenario: a person's run is never held {#coding-loop/FR-210/S5}
- **GIVEN** the state of S1
- **WHEN** a person runs `mix lagrange.loop run F1`
- **THEN** a loop starts F1, and the command prints `untouched changes: 5, ceiling 3`

#### Scenario: a hold with nothing to start but features {#coding-loop/FR-210/S6}
- **GIVEN** the state of S1 with no hardening change startable
- **WHEN** the watch reads the base twice, then a hardening change is approved and the watch reads again
- **THEN** the inbox holds one item after the first read and the same one after the second, naming 5, 3 and the three ways out, and the third read starts the hardening change and clears the item

### Requirement: `coding-loop/FR-211` - a share of the lanes goes to hardening changes

A lane's kind SHALL be the `lane_kind` of its change (`verification/FR-1152`);
a line (`coding-loop/FR-038`) SHALL hold changes of one lane kind. With
`loop: [hardening_share: {n, d}]` (default `{1, 3}`, integers, `d`
positive), the watch SHALL fill each free slot of a read in start order
with a hardening change when `hardening * d < n * (lanes + 1)`, where
`lanes` counts the live code loops and the starts already chosen in this
read and `hardening` those among them of kind `hardening`, and with a
feature change otherwise. A slot SHALL take a change of the other kind
when none of the due kind is startable, so a slot never idles for want of
a hardening change, and every free slot SHALL go to hardening while
`coding-loop/FR-210` holds the features. Within a kind, starts SHALL keep
the order of `coding-loop/FR-016`. `{0, d}` SHALL turn the reservation
off. `status` SHALL print the live lanes by kind and the share in use.

#### Scenario: one lane in three {#coding-loop/FR-211/S1}
- **GIVEN** `{1, 3}`, an empty machine with room for six loops, and six startable feature changes and six startable hardening changes with no lock conflict
- **WHEN** the watch reads the base
- **THEN** it starts, in this order, hardening, feature, feature, hardening, feature, feature

#### Scenario: live lanes count {#coding-loop/FR-211/S2}
- **GIVEN** `{1, 3}`, room for three loops, two live feature loops, and one startable change of each kind
- **WHEN** the watch reads the base
- **THEN** it starts the hardening change

#### Scenario: no hardening change to start {#coding-loop/FR-211/S3}
- **GIVEN** `{1, 3}`, an empty machine with room for two loops, and startable feature changes only
- **WHEN** the watch reads the base
- **THEN** it starts two feature changes

#### Scenario: features held {#coding-loop/FR-211/S4}
- **GIVEN** the hold of `coding-loop/FR-210` in force, room for three loops and five startable hardening changes
- **WHEN** the watch reads the base
- **THEN** it starts three hardening changes

#### Scenario: the reservation off {#coding-loop/FR-211/S5}
- **GIVEN** `{0, 3}` and startable changes of both kinds, a feature change first by priority
- **WHEN** the watch reads the base
- **THEN** it starts them in the order of `coding-loop/FR-016` whatever their kind

#### Scenario: a line is of one kind {#coding-loop/FR-211/S6}
- **GIVEN** room for two loops, and two small startable changes in one package, one feature and one hardening, that would form a line otherwise
- **WHEN** the watch reads the base
- **THEN** it starts them as two loops, never as one line
