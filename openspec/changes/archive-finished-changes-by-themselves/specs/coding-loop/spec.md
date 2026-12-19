## MODIFIED Requirements

### Requirement: `coding-loop/FR-269` — the loop archives a change that arrives finished

When a code loop starts on an open change whose `tasks.md` holds at least
one task and every task ticked, the runner SHALL NOT start a coder, run the
radius's `finish:` commands or a reviewer for it. When every reason `Gatehouse.OpenSpec.ArchiveReady` gives is a finding of
the archived tree (`after archive:`), it SHALL run one repair task with
them, up to `finish_repairs:` times, and archive after it; when it gives
another reason, it SHALL park the change with an inbox item naming each
reason. Otherwise it SHALL archive the change in one
runner commit and land it on the base (`coding-loop/FR-032`), sending a
refused archive or a red landing gate to a repair run as
`coding-loop/FR-020` does.

The watch SHALL start such a change when it is approved, even after a code
loop of it ran, at most once per base commit, and SHALL leave it waiting
while an open person item of the inbox names it. A `critical` change with
every task ticked SHALL NOT be started by the watch; it SHALL wait with a
person item naming `mix lagrange.loop run CHANGE`.

#### Scenario: a change ticked on the base is archived and lands without a coder {#coding-loop/FR-269/S1}
- **GIVEN** a base holding an approved change whose every task is ticked and whose code is on the base
- **WHEN** a code loop runs the change
- **THEN** no coder or reviewer session starts, the base holds an archive commit and a merge commit naming the change, the change is under `openspec/changes/archive/`, and the loop's log holds `archived` and `landed` for it

#### Scenario: a reason against the archive parks the change with it {#coding-loop/FR-269/S2}
- **GIVEN** a change of S1 with an SCR that has no decision
- **WHEN** a code loop runs the change
- **THEN** the base is unchanged and an open person item names the change and the undecided SCR

#### Scenario: a red landing gate on the archived tree goes to a repair, then lands {#coding-loop/FR-269/S3}
- **GIVEN** a change of S1 whose `finish_gate` fails on the archived tree and passes after one coder run
- **WHEN** a code loop runs the change
- **THEN** one repair task `finish-1` runs with the gate's findings, and the change lands after it

#### Scenario: the watch starts a finished change again on a new base commit {#coding-loop/FR-269/S4}
- **GIVEN** an approved change with every task ticked, a code loop of it that ran at an earlier base commit, and no open person item naming it
- **WHEN** the start rule decides at a new base commit
- **THEN** the change starts; at a base commit where a code loop of it already started, or while a person item names it, it waits with the reason

#### Scenario: a finished critical change waits on a person {#coding-loop/FR-269/S5}
- **GIVEN** an approved `critical` change with every task ticked
- **WHEN** the watch ticks
- **THEN** the change does not start and an open person item names it and `mix lagrange.loop run`

#### Scenario: a scenario the archived tree leaves unlinked goes to a repair {#coding-loop/FR-269/S8}
- **GIVEN** a change of S1 whose scenario no test is keyed by, and a coder run that adds `@tag scenario:` to the test that proves it
- **WHEN** a code loop runs the change
- **THEN** one repair task `finish-1` runs naming the unlinked scenario, and the change lands after it with no archive_ready inbox item
