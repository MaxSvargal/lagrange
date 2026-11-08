## ADDED Requirements

### Requirement: `verification/FR-1167` - a failure class has a derived key, and the journal promotes a class

`Gatehouse.Lessons.class_key/1` SHALL return, for a signature of
`verification/FR-1013`, the signature with each backticked or quoted span,
each token that holds a `/` or ends in `.ex`, `.exs`, `.md`, `.yaml`, `.yml`
or `.tsv`, and each dotted module name of two or more capitalized segments
replaced by `<x>`. Two signatures with the same key SHALL be one class. The
key SHALL NOT be stored: the journal and the ledger keep their six columns.
`mix lagrange.lessons` SHALL promote a class that has 3 or more journal rows
in 14 days whatever their signatures, appending those rows `open`, and its
output SHALL print the class key with its row count. A signature promoted by
`verification/FR-1015` SHALL be promoted once only.

#### Scenario: three migrations are one class {#verification/FR-1167/S1}
- **GIVEN** three journal rows whose signatures read `migrations.check: migration m1 has an unregistered @contraction`, with `m1` replaced by three file names
- **WHEN** `mix lagrange.lessons` runs
- **THEN** one class with count 3 is printed and the three rows are appended to `openspec/lessons.tsv`

#### Scenario: two different failures are two classes {#verification/FR-1167/S2}
- **GIVEN** one row of `source_rules: <x> holds a hardcoded port` and one of `migrations.check: <x> has an unregistered @contraction`
- **WHEN** the keys are computed
- **THEN** they differ

#### Scenario: outside the window {#verification/FR-1167/S3}
- **GIVEN** three rows of one class dated 20 days apart
- **WHEN** `mix lagrange.lessons` runs
- **THEN** no class is promoted by this requirement

#### Scenario: a signature promoted once {#verification/FR-1167/S4}
- **GIVEN** three rows of one signature, which `verification/FR-1015` promotes
- **WHEN** `mix lagrange.lessons` runs twice
- **THEN** the ledger holds those three rows once

### Requirement: `verification/FR-1168` - a lane that clears a failure class leaves a record of the sweep

`mix gatehouse.handback` SHALL read the failure reports (`gates/FR-020`) the
lane's worktree kept since the lane's first commit. A class SHALL be cleared
when its key is in the `fail` entries of an earlier report and not in the
newest. For each cleared class the hand-back SHALL require, in a commit of
the lane (`BASE..HEAD`), trailers `Failure-class: <id>`, `Swept: <how>` and
`Sites: <found>/<fixed>`, `<id>` being the first 8 hex of the SHA-256 of the
key. `Sites` SHALL hold two equal whole numbers of 1 or more. When the record
is missing, malformed or unequal, the hand-back SHALL fail after the
whole-tree checks pass, SHALL print for each cleared class its id, its key,
the sites in the earlier report, and the trailer lines to add, and SHALL
record a failed step `failure_record` in the verdict. A class that cleared
only as `flake` or `environment` SHALL NOT need a record. A lane with no
kept report SHALL need none.

#### Scenario: a cleared class with no record {#verification/FR-1168/S1}
- **GIVEN** a lane whose first report holds the contraction failure of three migrations and whose newest report holds none, and no commit trailer
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it exits non-zero, the verdict has a failed step `failure_record`, and the message names the class id, key and the three sites with the lines to add

#### Scenario: a complete record passes {#verification/FR-1168/S2}
- **GIVEN** the lane of S1 with a commit carrying `Failure-class`, `Swept` and `Sites: 3/3`
- **WHEN** `mix gatehouse.handback` runs
- **THEN** the `failure_record` step passes

#### Scenario: sites found and not fixed {#verification/FR-1168/S3}
- **GIVEN** the lane of S1 with `Sites: 3/2`
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it fails naming the unequal numbers

#### Scenario: a flake needs no record {#verification/FR-1168/S4}
- **GIVEN** a lane whose only cleared entry was class `flake` in the earlier report
- **WHEN** `mix gatehouse.handback` runs
- **THEN** the `failure_record` step passes with no trailer

#### Scenario: failed checks hide the record check {#verification/FR-1168/S5}
- **GIVEN** the lane of S1 whose whole-tree checks also fail
- **WHEN** `mix gatehouse.handback` runs
- **THEN** the verdict's failed steps are those of the whole-tree checks and no `failure_record` step runs

### Requirement: `verification/FR-1169` - a record names a guard the lane wrote, or why there is none

A record SHALL also carry either `Guard: <path>[, <path>]` or `No-guard:
<text>`. Each guard path SHALL exist in the merged tree, SHALL be touched by
a commit of the lane (added or changed), and SHALL be a source rule module
listed in `.gatehouse.exs`, a gate step module or a test file whose
`# guards:` line (`docs/agents/testing-evidence.md`) names the class id.
`No-guard` SHALL be the path of an existing SCR under the lane's change whose
`Status:` line is present, or a reason of at least 40 characters. The
hand-back SHALL refuse a record with neither or with both, a guard path that
fails these tests, and a `Guard:` of a source rule whose hits on the merged
tree are not zero or are excused by a ceiling row the lane wrote. It SHALL
print the reason for each refusal.

#### Scenario: no guard and no reason {#verification/FR-1169/S1}
- **GIVEN** a record with `Failure-class`, `Swept` and `Sites: 3/3` and neither `Guard` nor `No-guard`
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it fails naming the missing line

#### Scenario: a guard the lane did not write {#verification/FR-1169/S2}
- **GIVEN** a record whose `Guard:` names a source rule that no commit of the lane touches
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it fails naming the rule as not the lane's

#### Scenario: a rule with hits left under a ceiling row {#verification/FR-1169/S3}
- **GIVEN** a record whose `Guard:` is a new source rule with two hits on the merged tree, and a ceiling row the lane wrote for 2
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it fails naming the hits and the row

#### Scenario: a short reason {#verification/FR-1169/S4}
- **GIVEN** a record with `No-guard: hard`
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it fails and asks for 40 characters or an SCR path

#### Scenario: an SCR is a reason {#verification/FR-1169/S5}
- **GIVEN** a record with `No-guard:` naming an existing SCR of the lane's change
- **WHEN** `mix gatehouse.handback` runs
- **THEN** the step passes

### Requirement: `verification/FR-1170` - a guard must fail on the defect it guards

After `verification/FR-1169` passes, the hand-back SHALL copy the merged tree,
put each file the lane's fix commits changed, other than the guard's own
files and test files, back to its content at `BASE`, and run the guard there:
a source rule over the tree, a gate step, or the test file. The guard SHALL
fail, and its failure SHALL name the class's file or message. A guard that
passes SHALL fail the hand-back as `guard passes on the defect`. A copy that
does not compile SHALL leave the guard `unproven`, and the hand-back SHALL
accept an `unproven` guard only when the record also carries `Fault-injection:`
and `Caught-by:` lines in the form of `docs/agents/testing-evidence.md` and
the named `Caught-by` file exists. A record with `No-guard` SHALL skip this
check. The copy SHALL be removed afterward and the lane's worktree SHALL be
unchanged.

#### Scenario: a guard that catches the old file {#verification/FR-1170/S1}
- **GIVEN** a lane that fixed a migration and added a rule that fails a migration with an unregistered contraction
- **WHEN** `mix gatehouse.handback` runs
- **THEN** the guard fails on the base content of the migration and the step passes

#### Scenario: a guard that cannot fail {#verification/FR-1170/S2}
- **GIVEN** the lane of S1 with a rule that matches nothing
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it fails with `guard passes on the defect`

#### Scenario: an unproven guard needs a record {#verification/FR-1170/S3}
- **GIVEN** a lane whose base content of the fixed file does not compile against the new modules, and a record without `Fault-injection` lines
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it fails naming the guard as unproven, and passes when the two lines and the `Caught-by` file are present

#### Scenario: nothing is left behind {#verification/FR-1170/S4}
- **GIVEN** any run of S1 to S3
- **WHEN** the hand-back ends
- **THEN** no copy remains and `git status` of the lane shows no change

### Requirement: `verification/FR-1171` - the weekly report counts classes cleared, guarded and recurred

`mix gatehouse.metrics` SHALL print a section of failure classes for the
period: the number cleared (distinct `Failure-class` ids in commits that
landed in the period), how many have a `Guard`, how many a `No-guard` with
the first 60 characters of each reason, and the number that recurred, a class
being recurred when a journal row of its key is dated after the commit that
holds its record. Each recurred class SHALL print its id, key, guard and the
row date. A period with none SHALL print the section with zeros. The section
SHALL change no file.

#### Scenario: a recurrence after a guard {#verification/FR-1171/S1}
- **GIVEN** a landed record with `Guard:` and a journal row of the same class dated later
- **WHEN** `mix gatehouse.metrics` runs
- **THEN** the class is listed as recurred with its guard and the row's date

#### Scenario: guarded and unguarded are counted {#verification/FR-1171/S2}
- **GIVEN** three landed records, two with `Guard:` and one with `No-guard:`
- **WHEN** `mix gatehouse.metrics` runs
- **THEN** the section reads 3 cleared, 2 guarded, 1 with a reason, and prints the reason's first 60 characters

#### Scenario: an empty period {#verification/FR-1171/S3}
- **GIVEN** no landed record in the period
- **WHEN** `mix gatehouse.metrics` runs
- **THEN** the section prints zeros and the exit status is 0
