## ADDED Requirements

### Requirement: `coding-loop/FR-10026` - only precommit refuses a landing

A landing SHALL be refused only by the precommit of the lane's own tree or by the gate of the merged tree at landing. A red prove of `main`, a red full suite, a red prepush or `mix check`, a red staging deploy, a warning, an advisory or a measurement SHALL NOT refuse, park or hold a run start, a lane start, a hand-back or a landing; each SHALL open fix-forward work for its owner instead. A land queue's lander SHALL start while `main` is red, and a train red only on steps and tests the record of `main` holds red SHALL land by default.

#### Scenario: a finished change lands while main is red {#coding-loop/FR-10026/S1}
- **GIVEN** a red `main`, its landing hold still recorded, and a finished change whose merged tree passes its gate
- **WHEN** the runner lands the change through the land queue
- **THEN** the change lands and `main` moves to its merge; a merged tree whose gate is red is refused and `main` stays

#### Scenario: a red main starts the lander {#coding-loop/FR-10026/S2}
- **GIVEN** a red `main`, its landing hold still recorded, and one queued entry with no live owner
- **WHEN** the watch asks the train to start the lander
- **THEN** the lander is started

#### Scenario: a train red only where its base is red lands by default {#coding-loop/FR-10026/S3}
- **GIVEN** no `base_red` setting and a train whose check is red only on a step the base's record holds red
- **WHEN** the lander judges the train
- **THEN** every entry lands and none is held

### Requirement: `coding-loop/FR-10027` - a hold of a retired kind lifts itself

The watch SHALL lift, on each tick, every active hold of a kind nothing places any more, with `lifted_by: "platform"`. The landing hold `landing:REPO` is such a kind.

#### Scenario: an old landing hold lifts itself {#coding-loop/FR-10027/S1}
- **GIVEN** an active hold `landing:resher` and an active hold `change:c`
- **WHEN** the watch's hold pass runs
- **THEN** `landing:resher` is lifted by `platform` and `change:c` stays

### Requirement: `coding-loop/FR-1959` - main is proven within 60 minutes of a landing, and a red main holds nothing

When the green ref of a repository is not its main tip and no full prove of the tip younger than 60 minutes runs, the checker SHALL raise `main:unproven`; when the prove of the tip is red it SHALL raise `main:red` and open one fix item for the landing's owner, and SHALL place no hold: landings go on (`coding-loop/FR-10026`).

#### Scenario: an unproven main past its bound is an alert {#coding-loop/FR-1959/S1}
- **GIVEN** a main tip landed 61 minutes ago, a green ref on its parent and no prove running
- **WHEN** the checker runs
- **THEN** one `main:unproven` alert names the repository and the tip

#### Scenario: a red main opens a fix item and holds nothing {#coding-loop/FR-1959/S2}
- **GIVEN** a red full prove of the main tip
- **WHEN** the checker runs twice
- **THEN** no hold is active, and one fix item, addressed to the landing's owner, names the tip and the failed step

## MODIFIED Requirements

### Requirement: `coding-loop/FR-1968` - one record of main lets a batch land through main's own red

Each repository's land queue SHALL keep one record of the last full prove of `main`: its sha, `green` or `red`, the red steps, the failing tests, the log and the last green sha. Only the prove of `main` SHALL write it. Under `land: [base_red: :land]`, the default, a batch whose check is red only on steps the record holds red, and only on tests the record holds failing, SHALL land, with `base_red` and the record's sha in its land-log row, and SHALL hold no entry. A batch with a red step or failing test the record does not hold SHALL be the tree's red as `coding-loop/FR-850` says. A red record SHALL open one inbox item `main-red:REPO` naming the sha, steps, tests and log; the next green record SHALL close it.

#### Scenario: a batch red only where main is red lands {#coding-loop/FR-1968/S1}
- **GIVEN** `base_red: :land`, a record red on step `package_surface`, and a batch whose check is red on `package_surface` only
- **WHEN** the lander judges the batch
- **THEN** the batch lands, its land-log row carries `base_red` with the record's sha, and no entry is held

#### Scenario: a new failing test in a red step is the tree's {#coding-loop/FR-1968/S2}
- **GIVEN** a record red on step `package_tests` with failing test `t1`, and a batch red on `package_tests` with failing tests `t1` and `t2`
- **WHEN** the lander judges the batch
- **THEN** the batch is the tree's red, and `Split` splits or holds it as `coding-loop/FR-850` says

#### Scenario: with base_red: :rerun a base red keeps its rerun {#coding-loop/FR-1968/S3}
- **GIVEN** `base_red: :rerun` and a batch red on a step the base fails too
- **WHEN** the lander judges the batch
- **THEN** it reruns once and then holds every entry with cause `base`, as `coding-loop/FR-850/S7` says

#### Scenario: a red record opens one item and a green one closes it {#coding-loop/FR-1968/S4}
- **GIVEN** two red proves of `main` at the same sha and then a green prove
- **WHEN** each prove writes the record
- **THEN** one `main-red:REPO` item is opened after the first, none after the second, and the green prove closes it

## REMOVED Requirements

### Requirement: `coding-loop/FR-1959` - main is green on the full suite within 60 minutes of a landing

**Reason**: a red main stops no landing (`coding-loop/FR-10026`). The id stays, with a new title and a new title of S2.
**Migration**: `coding-loop/FR-1959` under ADDED.
