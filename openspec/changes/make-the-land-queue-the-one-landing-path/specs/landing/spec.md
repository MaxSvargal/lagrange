## ADDED Requirements

### Requirement: `coding-loop/FR-1966` - an entry carries one priority and urgent entries form their own batches first

A land-queue entry SHALL carry a priority, `urgent` or `normal`; an entry without one SHALL read as `normal`. `mix gatehouse.land enqueue BRANCH --urgent --grant ID --reason TEXT` SHALL queue an urgent entry and SHALL refuse `--urgent` without a grant the grants table holds for `hotfix`. While any urgent entry is queued and not held, the train former SHALL pick only urgent entries, at most `max_lanes`, in queue order, and an urgent entry SHALL be due at once, without the settle window. Otherwise the former SHALL pick as `coding-loop/FR-849` says.

#### Scenario: urgent entries form a batch of their own ahead of older normal ones {#coding-loop/FR-1966/S1}
- **GIVEN** queued entries `a` and `b` (normal, oldest first), then `u1` and `u2` (urgent), and `max_lanes` 3
- **WHEN** the former picks the next batch
- **THEN** the batch is `u1` and `u2` in that order, and `a` and `b` stay queued

#### Scenario: an urgent entry is due at once {#coding-loop/FR-1966/S2}
- **GIVEN** one urgent entry queued one second ago and `settle_s` 300
- **WHEN** the former asks whether a batch is due
- **THEN** it is due

#### Scenario: no urgent entry picks as before {#coding-loop/FR-1966/S3}
- **GIVEN** normal entries only, one of them naming a change to approve
- **WHEN** the former picks the next batch
- **THEN** it picks as `coding-loop/FR-849` says, the approving entry first

### Requirement: `coding-loop/FR-1967` - one check policy decides what a batch passes and when main is proved

The lander SHALL read `land: [check:, prove:]` from `.gatehouse.exs`: `check` is `:affected` (the affected selection of the batch's merged tree) or `:full` (the prepush), default `:full`; `prove` is `:before` or `:after`, default `:before`. With `prove: :before` the lander SHALL behave as `coding-loop/FR-849` and `coding-loop/FR-850` say. With `prove: :after` the lander SHALL land a batch once its check is green, SHALL then queue one full prove of the new `main`, SHALL replace a queued prove of an older `main` of the same repository by the newer one, and SHALL form the next batch without waiting for the prove.

#### Scenario: a batch lands after its check and main is proved after {#coding-loop/FR-1967/S1}
- **GIVEN** `prove: :after`, a green check and a queue of two batches' worth of entries
- **WHEN** the lander drains the queue
- **THEN** each batch is landed, then handed to the prove of `main`, in that order, and the second batch's check runs before the first prove ends

#### Scenario: a newer main replaces a queued prove {#coding-loop/FR-1967/S2}
- **GIVEN** a queued prove of `main` at `m1` and a batch that lands `m2`
- **WHEN** the prove of `m2` is queued
- **THEN** the queue holds one prove, of `m2`, and the prove of `m1` is recorded as superseded

#### Scenario: the default policy is unchanged {#coding-loop/FR-1967/S3}
- **GIVEN** no `check` or `prove` setting
- **WHEN** the lander drains a queue
- **THEN** it proves each batch fully before landing it and queues no prove of `main`

### Requirement: `coding-loop/FR-1968` - one record of main lets a batch land through main's own red

Each repository's land queue SHALL keep one record of the last full prove of `main`: its sha, `green` or `red`, the red steps, the failing tests, the log and the last green sha. Only the prove of `main` SHALL write it. With `land: [base_red: :land]`, a batch whose check is red only on steps the record holds red, and only on tests the record holds failing, SHALL land, with `base_red` and the record's sha in its land-log row, and SHALL hold no entry. A batch with a red step or failing test the record does not hold SHALL be the tree's red as `coding-loop/FR-850` says. A red record SHALL open one inbox item `main-red:REPO` naming the sha, steps, tests and log; the next green record SHALL close it.

#### Scenario: a batch red only where main is red lands {#coding-loop/FR-1968/S1}
- **GIVEN** `base_red: :land`, a record red on step `package_surface`, and a batch whose check is red on `package_surface` only
- **WHEN** the lander judges the batch
- **THEN** the batch lands, its land-log row carries `base_red` with the record's sha, and no entry is held

#### Scenario: a new failing test in a red step is the tree's {#coding-loop/FR-1968/S2}
- **GIVEN** a record red on step `package_tests` with failing test `t1`, and a batch red on `package_tests` with failing tests `t1` and `t2`
- **WHEN** the lander judges the batch
- **THEN** the batch is the tree's red, and `Split` splits or holds it as `coding-loop/FR-850` says

#### Scenario: without the setting a base red keeps its rerun {#coding-loop/FR-1968/S3}
- **GIVEN** no `base_red` setting and a batch red on a step the base fails too
- **WHEN** the lander judges the batch
- **THEN** it reruns once and then holds every entry with cause `base`, as `coding-loop/FR-850/S7` says

#### Scenario: a red record opens one item and a green one closes it {#coding-loop/FR-1968/S4}
- **GIVEN** two red proves of `main` at the same sha and then a green prove
- **WHEN** each prove writes the record
- **THEN** one `main-red:REPO` item is opened after the first, none after the second, and the green prove closes it

### Requirement: `coding-loop/FR-1969` - a red main names its batch and opens a fix-forward item

When the prove of `main` is red with a failing step or test the previous record did not hold, the lander SHALL take as suspects the batches landed since the record's last green sha, in landing order. One suspect batch of one entry SHALL be the culprit. One suspect batch of several entries SHALL be split by `coding-loop/FR-850`'s halves with the failing tests alone as the check. Several suspect batches SHALL be judged by the failing tests alone on each landed `main`, oldest first, and the first red one SHALL name its batch. The culprit's entry SHALL get one inbox item `fixforward:REPO:BRANCH` naming the steps, the tests and the log. The lander SHALL NOT revert `main` and SHALL keep landing batches meanwhile.

#### Scenario: one batch of one entry is the culprit at once {#coding-loop/FR-1969/S1}
- **GIVEN** a green record at `m0`, one batch of entry `a` landed as `m1`, and a red prove of `m1` on test `t1`
- **WHEN** the lander reads the prove
- **THEN** one item `fixforward:REPO:lane/a` names `t1` and the log, and no test runs again

#### Scenario: the first red landed main names its batch {#coding-loop/FR-1969/S2}
- **GIVEN** a green record at `m0`, batches `B1`, `B2` and `B3` landed as `m1`, `m2` and `m3`, `t1` failing from `m2` on, and a red prove of `m3`
- **WHEN** the lander searches
- **THEN** `t1` runs alone on `m1` (green) and `m2` (red) only, and the culprit is found within `B2`

#### Scenario: landing goes on while main is red {#coding-loop/FR-1969/S3}
- **GIVEN** a red record and a queued batch whose check is green
- **WHEN** the lander ticks
- **THEN** the batch lands and `main` is not reverted

### Requirement: `coding-loop/FR-1970` - the seat entry admits runs by the class its caller names

`lagrange-lane-gate REPO GATE` SHALL take `--class main|land|lane`, default `lane`, and `--urgent` with class `land`. When a seat frees, it SHALL go to the oldest waiting run of the highest class, `main` before `land` before `lane`, and within `land` an urgent run before a normal one. The class SHALL come only from the argument, never from a ref name.

#### Scenario: a prove of main takes the next seat {#coding-loop/FR-1970/S1}
- **GIVEN** one busy seat, then a waiting `lane` run, a waiting `land` run and a waiting `main` run, in that order
- **WHEN** the seat frees
- **THEN** the `main` run takes it, then the `land` run, then the `lane` run

#### Scenario: a ref name sets no class {#coding-loop/FR-1970/S2}
- **GIVEN** a run without `--class` whose commit is the tip of `hotfix/x`
- **WHEN** it waits for a seat
- **THEN** it waits as a `lane` run

### Requirement: `coding-loop/FR-1971` - the bridge's line count is a ceiling that only goes down

`ops/baselines/bridge_lines.ceiling` SHALL hold the line count of `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-trainq`. A source rule SHALL run on every diff that touches either file: a script longer than the ceiling SHALL be red naming the file, its count and the ceiling; a script shorter than an unchanged ceiling SHALL be red asking the same commit to lower the ceiling to its count. A deleted script SHALL pass when the ceiling file is deleted with it.

#### Scenario: a grown bridge is red {#coding-loop/FR-1971/S1}
- **GIVEN** a ceiling of 2177 and a diff that makes the script 2180 lines
- **WHEN** the rule runs
- **THEN** it is red naming the script, 2180 and 2177

#### Scenario: a port lowers the ceiling in the same commit {#coding-loop/FR-1971/S2}
- **GIVEN** a ceiling of 2177 and a diff that makes the script 2100 lines
- **WHEN** the rule runs with the ceiling unchanged, and again with the ceiling at 2100
- **THEN** the first run is red asking for 2100 and the second is green
