## ADDED Requirements

### Requirement: `verification/FR-1391` - an SCR number is allocated, not counted from the worktree

`mix gatehouse.openspec.scr_new CHANGE SLUG` SHALL write
`openspec/changes/CHANGE/scr/NNN-SLUG.md` from the SCR template, with
`NNN` the lowest three-digit number above every number the change's
SCRs hold on the base, in every branch's claim on the shared remote,
and in the local reservations of the clone. It SHALL take the number
under the reservation file and lock of `verification/FR-1105` and
claim it on the remote as `verification/FR-1158` claims an id, keyed
`scr:CHANGE:NNN`. It SHALL print the path. When the remote cannot be
reached it SHALL take the number from the base and the reservations,
and say the claim is local only. It SHALL refuse a change that does
not exist, naming it.

#### Scenario: two worktrees take two numbers {#verification/FR-1391/S1}
- **GIVEN** a change whose base holds SCRs 001 to 015, and two worktrees of one clone
- **WHEN** `scr_new` runs in each at the same time
- **THEN** one writes `016-...` and the other `017-...`

#### Scenario: a claim on another branch is skipped {#verification/FR-1391/S2}
- **GIVEN** the base holds SCRs 001 to 015 and another clone's branch has claimed `scr:CHANGE:016` on the remote
- **WHEN** `scr_new` runs
- **THEN** it writes `017-...`

#### Scenario: an unreachable remote takes a local number {#verification/FR-1391/S3}
- **GIVEN** a remote that cannot be reached
- **WHEN** `scr_new` runs
- **THEN** it writes the next number over the base and the reservations and prints that the claim is local only

### Requirement: `verification/FR-1392` - openspec.check names two SCRs of one number

`mix openspec.check` SHALL fail its `scr numbers` step when two SCR
files of one change share a number, naming both paths and the command
`mix gatehouse.openspec.renumber CHANGE` that moves the undecided one.

#### Scenario: a duplicate fails the check {#verification/FR-1392/S1}
- **GIVEN** a change holding `scr/016-a.md` and `scr/016-b.md`
- **WHEN** `openspec.check` runs
- **THEN** the `scr numbers` step fails naming both files and the renumber command

#### Scenario: distinct numbers pass {#verification/FR-1392/S2}
- **GIVEN** a change holding `scr/016-a.md` and `scr/017-b.md`
- **WHEN** `openspec.check` runs
- **THEN** the `scr numbers` step passes

### Requirement: `verification/FR-1393` - a landing moves a colliding undecided SCR

`mix gatehouse.openspec.renumber CHANGE` SHALL also move each SCR the
branch added whose number the base already holds for that change to a
number taken as `verification/FR-1391` takes one, renaming the file
and rewriting `SCR NNN`, `scr/NNN-` and the file name wherever the
branch's diff and its change's files cite them, and SHALL print each
move. The loop's landing SHALL run it before it merges a branch and
commit the moves on the branch with the subject `Renumber SCR NNN to
MMM`. An SCR whose text holds a decision (`verification/FR-1135`)
SHALL never be moved; a collision with one SHALL refuse the landing,
naming both paths.

#### Scenario: a branch's new SCR moves to a free number {#verification/FR-1393/S1}
- **GIVEN** a base whose change holds `scr/016-a.md`, and a branch that adds `scr/016-b.md` cited as `SCR 016` in its tasks
- **WHEN** the landing runs
- **THEN** the branch's file becomes `scr/017-b.md`, its tasks cite `SCR 017`, the base's `016-a.md` is unchanged, and the output names the move

#### Scenario: a decided SCR is never moved {#verification/FR-1393/S2}
- **GIVEN** a branch that adds `scr/016-b.md` holding `Decision: accepted` while the base holds `scr/016-a.md`
- **WHEN** the landing runs
- **THEN** the landing is refused naming both paths and no file moves
