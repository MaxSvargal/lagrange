## ADDED Requirements

### Requirement: `coding-loop/FR-269` — the loop archives a change that arrives finished

When a code loop starts on an open change whose `tasks.md` holds at least
one task and every task ticked, the runner SHALL NOT start a coder, run the
radius's `finish:` commands or a reviewer for it. It SHALL park the change
with an inbox item naming each reason `Gatehouse.OpenSpec.ArchiveReady`
gives, when it gives one. Otherwise it SHALL archive the change in one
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

### Requirement: `coding-loop/FR-270` — a product's archive steps run on the archived tree

The runner SHALL run each command `loop: [archive:]` lists, in order, in
the change's worktree after `openspec archive` and the lock and before the
archive commit, in every finish that archives. A command that exits
non-zero SHALL undo the archive and SHALL be a finding naming the command,
its exit status and its output's tail, handled as a refused archive. A
repair task opened by an archive or landing finding SHALL state that the
change's directory moved under `openspec/changes/archive/`.

#### Scenario: archive steps run before the archive commit {#coding-loop/FR-270/S1}
- **GIVEN** `loop: [archive: [CMD]]` where CMD writes the list of files under `openspec/changes/archive/` to a file outside the worktree
- **WHEN** the runner archives a change
- **THEN** the file names the archived change's directory, and the archive commit is the worktree's head after it

#### Scenario: a failing archive step undoes the archive and goes to a repair {#coding-loop/FR-270/S2}
- **GIVEN** an archive step that exits 3 printing `contract test failed`
- **WHEN** the runner archives a change
- **THEN** the worktree holds the open change and no archive commit, and repair task `finish-1` names the command, exit status 3 and `contract test failed`

#### Scenario: a contract test broken by the move reaches the coder with the move named {#coding-loop/FR-270/S3}
- **GIVEN** a change whose `contract/a_test.exs` reads a file by a path relative to its own directory, and a `finish_gate` that runs the change's contract tests from where they are
- **WHEN** the runner archives and lands the change
- **THEN** the base does not move, and the repair task's prompt holds the gate's finding and the archived directory's path
