## ADDED Requirements

### Requirement: `gates/FR-010` - a keyless full suite runs after each push to the trunk

After a push to `main` lands, the loop runner on the server SHALL fetch the
remote and, for the newest trunk head with no full-run result, run every
test file of every package and of `ops` with no recorded pass consulted
and none written for a keyed lane, under a heavy-run hold
(`testing/FR-935`), with no credential in the environment of any test. It
SHALL print the files it did not run for lack of a credential, naming each
tier, and the result SHALL say so. Heads that land while a run is in
progress SHALL make one next run, on the newest head. A test that fails
and passes when rerun alone (`testing/FR-1006`) SHALL be `warned`, not
red. The run SHALL write its result as a note on the head, with the status
(`green`, `warned` or `red`), the head, the last green head, the time and
the failing files, and SHALL push the note's ref, so that every checkout
reads it after a fetch. A run that cannot start or does not finish SHALL
leave no result for its head.

#### Scenario: a recorded pass is not consulted {#gates/FR-010/S1}
- **GIVEN** a fixture repository whose store holds a pass for every file, and one file that fails
- **WHEN** the full run runs at the head
- **THEN** it runs every file, and the result is `red` naming the one failing file

#### Scenario: no credential reaches a test {#gates/FR-010/S2}
- **GIVEN** an environment holding `ANTHROPIC_API_KEY` and a file that prints it
- **WHEN** the full run runs
- **THEN** the file sees it unset, and the result lists the tiers whose registry entries carry `needs:` as not run, each with its file count

#### Scenario: heads that land during a run become one run {#gates/FR-010/S3}
- **GIVEN** a run in progress at head A and heads B and C landed before it ends
- **WHEN** it ends
- **THEN** the next run is at C only, no run is made at B, and the result at C names the range from the last green head

#### Scenario: a test that passes alone is a warning {#gates/FR-010/S4}
- **GIVEN** a file that fails in the full run and passes three times when rerun alone
- **WHEN** the run ends
- **THEN** the status is `warned`, the file is named as `passes alone`, and the landing block of `gates/FR-011` is not set

#### Scenario: a killed run leaves no result {#gates/FR-010/S5}
- **GIVEN** a full run killed before it writes its note
- **WHEN** the next fetch happens
- **THEN** no note exists for that head, and the next run treats the head as having no result

### Requirement: `gates/FR-011` - a red full run stops the next landing until it is fixed or reverted

While the newest full-run note on `main` is `red` and no later head has a
`green` or `warned` note, the lander (`coding-loop/FR-155`) SHALL take no
queue entry except one enqueued with `--fixes HEAD`, where `HEAD` is the red
head, and SHALL refuse the others with the refusal of `gates/FR-012`
before it starts a gate. An entry enqueued `--fixes` SHALL land through the
same gate as any entry, and the block SHALL last until a full-run note on a
head that contains the fix is not `red`. A person SHALL be able to clear the
block with `mix gatehouse.main_red clear --reason TEXT`, which writes a
ledger row with the reason, the red head and the time, and which only a
person runs. When the lander cannot read the notes (the remote does not
answer, or the notes ref is absent), it SHALL land, print a warning naming
the cause, and SHALL NOT block. A head older than 24 hours with no note
SHALL be reported with the command that produces one.

#### Scenario: a red head refuses the next entry {#gates/FR-011/S1}
- **GIVEN** a trunk whose newest note is `red` and a queue holding one entry with no `--fixes`
- **WHEN** the lander runs
- **THEN** the entry stays in the queue unlanded, no gate ran for it, and the output is the refusal of `gates/FR-012`

#### Scenario: a fix lands through the block {#gates/FR-011/S2}
- **GIVEN** the trunk of S1 and an entry enqueued `--fixes` with the red head
- **WHEN** the lander runs
- **THEN** the entry lands through its gate, and the block remains until a later note is not `red`

#### Scenario: a green note on a later head lifts the block {#gates/FR-011/S3}
- **GIVEN** the trunk of S1 and a note `green` on a head that contains the fix
- **WHEN** the lander runs with an entry that has no `--fixes`
- **THEN** it lands the entry

#### Scenario: a red fix keeps the block {#gates/FR-011/S4}
- **GIVEN** a fix landed with `--fixes` and a note `red` on its head
- **WHEN** the lander runs with an unrelated entry
- **THEN** the entry is refused, and the refusal names the new red head

#### Scenario: a person clears it {#gates/FR-011/S5}
- **GIVEN** the trunk of S1 and a person-run `mix gatehouse.main_red clear --reason "tests fixed in the next lane"`
- **WHEN** the lander runs with an unrelated entry
- **THEN** it lands the entry, and the ledger holds a row with the reason and the red head; run by a loop actor, the same command is refused

#### Scenario: an unreadable result blocks nothing {#gates/FR-011/S6}
- **GIVEN** a remote that does not answer
- **WHEN** the lander runs with an unrelated entry
- **THEN** it lands the entry after a warning that names the cause

### Requirement: `gates/FR-012` - a red result names the commit range and the failing files

A `red` note, the lander's refusal and the report of `mix gatehouse.main_red`
SHALL name the last green head, the red head, the number of commits
between them, each commit's subject and each lane merge among them, and
each failing file with its first failure line and the command that reruns
it alone. With no green note in the history, they SHALL name the red head
and SHALL say that no green head is known. The refusal SHALL end with the
`fix:` line of `Gatehouse.Refusal` for the key `main_red.refused`, which
names the `--fixes` flag and the clear command, in the shape of
`Gatehouse.Refusal.friction/1`.

#### Scenario: a range of three commits {#gates/FR-012/S1}
- **GIVEN** a green note at head G, a red note at head R and three commits between them, one of them a merge of lane `lane/a`
- **WHEN** the refusal is printed
- **THEN** it names `G..R`, the three subjects, `lane/a`, and every failing file

#### Scenario: no green head is known {#gates/FR-012/S2}
- **GIVEN** a red note and no green note in the history of the head
- **WHEN** the refusal is printed
- **THEN** it names the red head and says no green head is known, and prints no range

#### Scenario: the refusal ends with a fix line {#gates/FR-012/S3}
- **GIVEN** any refusal of `gates/FR-011`
- **WHEN** it is printed
- **THEN** its last line is `fix:` followed by the row for `main_red.refused`, and the friction ledger holds the same row's key

#### Scenario: a failing file is reproducible {#gates/FR-012/S4}
- **GIVEN** a red note naming file `packages/x/test/y_test.exs`
- **WHEN** the report is printed
- **THEN** it holds `cd packages/x && mix test test/y_test.exs` for that file

### Requirement: `gates/FR-013` - the full suite replaces the warn-only Molecule run, and a contradicted pass is red

The full suite of `gates/FR-010` SHALL include every Molecule file that
`gates/FR-005` runs. A file whose current key holds a recorded pass and
which fails in the full suite SHALL make the status `red`, SHALL be named
with its key's inputs, and its pass SHALL be removed from the store. A
Molecule file that fails with no recorded pass SHALL make the status `red`
and be named as a failure. For a head the full suite has a result for,
the cadence of `gates/FR-005` (the tenth head, the day, and the 48-hour
warning) and its sentence that the run does not fail a push SHALL NOT
apply; `gates/FR-005` SHALL still run for a head the full suite has no
result for. A `green` full suite SHALL be recorded as the evidence that
the keyed passes of its head held.

#### Scenario: a contradicted pass is red {#gates/FR-013/S1}
- **GIVEN** a Molecule file recorded passing under its current key and a fake run in which it fails
- **WHEN** the full suite runs
- **THEN** the status is `red`, the file is named with its key's inputs, and its pass is gone from the store

#### Scenario: a failure with no pass is red and not a contradiction {#gates/FR-013/S2}
- **GIVEN** a Molecule file with no recorded pass that fails
- **WHEN** the full suite runs
- **THEN** the status is `red` and the file is named as a failure

#### Scenario: a covered head skips the old cadence {#gates/FR-013/S3}
- **GIVEN** a head with a full-suite note and a Molecule full run last recorded 25 hours ago
- **WHEN** `mix prepush` checks whether the old full run is due
- **THEN** it reports nothing, and for a head with no full-suite note it reports as `gates/FR-005` says

#### Scenario: a green run is evidence {#gates/FR-013/S4}
- **GIVEN** a `green` full suite at a head
- **WHEN** the note is read
- **THEN** it lists the number of files run and the number of keyed passes of the head that it confirmed
