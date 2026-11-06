## ADDED Requirements

### Requirement: `gates/FR-004` - a landed head with no canary result is reported, not skipped

When the pre-push hook starts the background canary of `testing/FR-295`
for a trunk head, it SHALL first write a push record under the
repository's common git directory naming the head, the time, and the
canary's pid and process start time. Before its first step, `mix
prepush` in any worktree SHALL read the newest push record whose head
`refs/remotes/origin/main` contains, and report that head's canary in
exactly one of three ways. With a canary ledger row for the head, it
SHALL print that result as `testing/FR-295` says. With no row and a
live canary, the recorded pid alive with the recorded start time, it
SHALL print `canary: running for SHA (pid N, started TIME)`. With no
row and no live canary, it SHALL print `canary: warned: no canary
result for SHA` in yellow, followed by the command that produces one,
`mix lagrange.canary --after-push SHA`, and the gate's own ledger row
for its `canary` step SHALL say `warned` and name the head. None of the
three SHALL fail the push. A push record whose head never landed SHALL
NOT be reported.

#### Scenario: a canary that died leaves no row {#gates/FR-004/S1}
- **GIVEN** a push record for a landed head `SHA` whose canary pid is no longer alive, and no canary ledger row for `SHA`
- **WHEN** `mix prepush` runs in another worktree
- **THEN** before its first step it prints `canary: warned: no canary result for SHA` and `mix lagrange.canary --after-push SHA`, its `canary` step's ledger row says `warned` naming `SHA`, and the push is not refused for it

#### Scenario: a canary still running {#gates/FR-004/S2}
- **GIVEN** a push record for a landed head `SHA` whose canary is a live process with the recorded start time, and no ledger row
- **WHEN** `mix prepush` runs
- **THEN** it prints `canary: running for SHA` with that pid, and no warning

#### Scenario: a reused pid is not a running canary {#gates/FR-004/S3}
- **GIVEN** the record of S1 whose pid now names another live process with a different start time
- **WHEN** `mix prepush` runs
- **THEN** it prints the warning of S1

#### Scenario: a recorded result is printed as before {#gates/FR-004/S4}
- **GIVEN** a push record for a landed head `SHA` and a canary ledger row for `SHA` that says `warned` for one product
- **WHEN** `mix prepush` runs
- **THEN** it prints that row's result as `testing/FR-295` says, and no line about a missing result

#### Scenario: a head that never landed {#gates/FR-004/S5}
- **GIVEN** the only push record names a head `refs/remotes/origin/main` does not contain
- **WHEN** `mix prepush` runs
- **THEN** it prints no canary line for that head

### Requirement: `gates/FR-005` - a periodic full Molecule run checks the keyed passes

The background run that the pre-push hook starts after a trunk push
SHALL, after the canary and under the same heavy-run hold
(`testing/FR-935`), run every tagged Molecule file of every package
whose tier declares `{:scenario, fallback}` (`testing/FR-1072`),
ignoring every recorded pass, when the full run is due. It SHALL be due
when no full run is recorded, when 10 trunk heads have landed since the
last one (`GATEHOUSE_MOLECULE_FULL_EVERY` sets the count), or when 24
hours have passed since the last one, whichever comes first. A file
whose current key holds a recorded pass and which fails in the full run
is a contradicted pass: the run SHALL print it with its key's inputs,
remove that pass from the store so the next gate runs the file, and
write a `molecule_full` ledger row at the head that says `warned` and
names each contradicted file. A file that fails with no recorded pass
SHALL be reported as a failure, not a contradiction. The run SHALL
record its head, time and outcome whatever it finds. The next `mix
prepush` SHALL print each contradicted file of the last full run before
its first step, and SHALL print `molecule_full: warned: no full run
since TIME` with the command when the last full run is older than 48
hours. `mix lagrange.molecule_full [SHA]` SHALL run it on request, due
or not. Neither the full run nor its report SHALL fail a push.

#### Scenario: a keyed pass the full run contradicts {#gates/FR-005/S1}
- **GIVEN** a Molecule file recorded passing under its current key, a fake run in which that file fails, and a full run that is due
- **WHEN** the background run after a landed push runs
- **THEN** it runs every Molecule file, names that file as a contradicted pass with its key's inputs, its pass is gone from the store, and the `molecule_full` row at the head says `warned` naming it

#### Scenario: the next gate reports and reruns it {#gates/FR-005/S2}
- **GIVEN** the state after S1
- **WHEN** `mix prepush` runs
- **THEN** it prints the contradicted file before its first step and runs that file in its Molecule tier

#### Scenario: the landing count makes it due {#gates/FR-005/S3}
- **GIVEN** a full run recorded an hour ago and 9 heads landed since
- **WHEN** a tenth head lands
- **THEN** the background run after it runs the full Molecule run, while after the ninth it ran none

#### Scenario: the day makes it due {#gates/FR-005/S4}
- **GIVEN** a full run recorded 25 hours ago and 1 head landed since
- **WHEN** another head lands
- **THEN** the background run after it runs the full Molecule run

#### Scenario: an overdue full run is reported {#gates/FR-005/S5}
- **GIVEN** a last full run recorded 49 hours ago
- **WHEN** `mix prepush` runs
- **THEN** it prints `molecule_full: warned: no full run since` that time and `mix lagrange.molecule_full`, and the push is not refused for it

#### Scenario: a failure with no keyed pass {#gates/FR-005/S6}
- **GIVEN** a Molecule file with no recorded pass, which fails in the full run
- **WHEN** the full run ends
- **THEN** it reports the file as failing and not as a contradicted pass
