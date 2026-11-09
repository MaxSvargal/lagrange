## ADDED Requirements

### Requirement: `verification/FR-1118` - a person-only action lives in one folder with one manifest

A person-only action of a change SHALL be one file under
`openspec/changes/<change>/person/`: a `.patch` the person applies to a
path agents may not write, or a `.md` naming an act outside the
repository. Its manifest SHALL be the lines before its first blank line
(for a patch, before its first `diff --git` or `---` line): a
`Recommended:` line, a `Blast-radius:` line whose value is `contained`,
`coupled` or `critical`, for a `.md` a `Command:` line, and optional
`Covers:` and `Due:` lines. A `.md` action SHALL be done when it holds a
line `Done: <YYYY-MM-DD> <who>`; a patch SHALL be done when `git apply
--reverse --check` accepts it. A task that waits on the person SHALL
carry the marker `{person: person/<file>}` naming an existing person
file, ticked or not; the item SHALL stay open until that file is done.
`mix openspec.check` SHALL report, each with the path and the fix: a
`.patch` or `.diff` in a change folder outside `person/`; a person file
whose manifest lacks a required line or holds another blast radius; a
`{person:` marker naming no file; and a task in an open change marked
`(attended`, `Attended`, `{operator:` or `Needs-person:`.

#### Scenario: a complete manifest passes {#verification/FR-1118/S1}
- **GIVEN** a change whose `person/001-gatehouse-exs.patch` starts with `Recommended: apply as is`, `Blast-radius: contained` and a blank line before its diff, and a task carrying `{person: person/001-gatehouse-exs.patch}`
- **WHEN** `mix openspec.check` runs
- **THEN** it reports nothing for the change

#### Scenario: a patch outside the folder {#verification/FR-1118/S2}
- **GIVEN** a change holding `patches/gatehouse-brief.patch` and `principle-x.patch` at its top
- **WHEN** `mix openspec.check` runs
- **THEN** it reports both paths, each with the fix `move it to person/`

#### Scenario: a manifest without its risk {#verification/FR-1118/S3}
- **GIVEN** a person file `person/002-sign-in.md` with `Recommended:` and `Command:` lines and no `Blast-radius:` line
- **WHEN** `mix openspec.check` runs
- **THEN** it reports the file naming the missing `Blast-radius:` line

#### Scenario: a legacy marker {#verification/FR-1118/S4}
- **GIVEN** an open change whose ticked task 4.1 holds an indented `Needs-person: apply ...` line and whose task 2.2 starts `(attended)`
- **WHEN** `mix openspec.check` runs
- **THEN** it reports both tasks, each with the fix `mark it {person: person/<file>}`

#### Scenario: a ticked task keeps its item open {#verification/FR-1118/S5}
- **GIVEN** a ticked task carrying `{person: person/003-rotate-key.md}` whose file has no `Done:` line
- **WHEN** `mix gatehouse.needs_person` runs, and again after `Done: 2026-11-07 owner` is added to the file
- **THEN** the first run lists an `external-action` item anchored at the file with its `Command:` line as the command, and the second lists none

### Requirement: `verification/FR-1119` - `mix gatehouse.needs_person` lists every pending item on the base and the unlanded lanes

`mix gatehouse.needs_person` SHALL compute the person items of
`verification/FR-1065` to `verification/FR-1068` and
`verification/FR-1118` for the tree of the base ref and for the tree of
each local branch matching `lanes: [branches:]` (default `lane/*` and
`loop/*`) whose tip the base does not hold, reading each tree from git
objects without a checkout or a write to any worktree. It SHALL list
each item id once, with `branches` naming every tree where the item is
open, `base` first. An item open on the base and done on a branch that
has not landed SHALL be listed with `answered on <branch>, not landed`.
An item open only on branches SHALL be listed with those branches.
`--here` SHALL restrict the read to the checkout's working tree, as
`mix gatehouse.openspec.person` does today; that task SHALL remain as an
alias of `--here` and print a deprecation line naming the new task. The
command SHALL exit 0 whatever it lists.

#### Scenario: an SCR written on a lane {#verification/FR-1119/S1}
- **GIVEN** a fixture repository whose base has no open SCR, and a branch `lane/a` not landed whose change holds an SCR with a `Recommended:` line and `Status: proposed`
- **WHEN** `mix gatehouse.needs_person` runs from the base checkout
- **THEN** it lists one `scr` item anchored at the SCR's path with `branches` equal to `["lane/a"]`

#### Scenario: an answer given on a lane {#verification/FR-1119/S2}
- **GIVEN** an SCR open on the base, and a branch `lane/b` not landed on which the same SCR says `Status: accepted` with its decision
- **WHEN** `mix gatehouse.needs_person` runs
- **THEN** the SCR is listed once, with `branches` equal to `["base"]` and the note `answered on lane/b, not landed`

#### Scenario: one item on two lanes {#verification/FR-1119/S3}
- **GIVEN** the same unapplied person patch on the base and on two unlanded lanes
- **WHEN** `mix gatehouse.needs_person --json` runs
- **THEN** the JSON holds one item for it whose `branches` are `base` and both lanes

#### Scenario: a landed lane is not read {#verification/FR-1119/S4}
- **GIVEN** a branch `lane/c` whose tip the base holds and whose tree holds an SCR the base answered
- **WHEN** `mix gatehouse.needs_person` runs
- **THEN** no item names `lane/c`

#### Scenario: the read writes nothing {#verification/FR-1119/S5}
- **GIVEN** two unlanded lanes, one of them checked out in a worktree with an uncommitted file
- **WHEN** `mix gatehouse.needs_person` runs
- **THEN** every ref, index and worktree file is as before, and the uncommitted file's content reaches no item

### Requirement: `verification/FR-1120` - every item carries its recommended answer and blast radius, and the queue reads as one question

Each item SHALL carry `blast_radius` and `branches` beside the fields of
`verification/FR-1065`. The blast radius SHALL be the person file's
`Blast-radius:` line; for an SCR, the first word of its `## Blast radius`
section; for an `approve` or task item, its change's `blast_radius:`;
for a `stale-lane` item, `contained`; and `coupled` for any other item
or when its source names none. An item with no recommendation SHALL be
listed under `needs a recommendation` ahead of the others, and the
command SHALL exit 0. `--question` SHALL print one message: a first
line with the item count per blast radius; then each item numbered, in
the order `critical`, `coupled`, `contained`, then by due date, each as
`N. [<radius>] <reason> - recommended: <recommendation> (<id>)`; then
one last line, `Reply "all as recommended", or give the numbers you
answer differently.` Items under `needs a recommendation` SHALL NOT be
numbered in the question; its first line SHALL count them apart.

#### Scenario: the radius comes from the source {#verification/FR-1120/S1}
- **GIVEN** a person patch with `Blast-radius: critical`, an SCR whose `## Blast radius` section starts with `contained`, and an `approve` item for a `coupled` draft
- **WHEN** `mix gatehouse.needs_person --json` runs
- **THEN** the three items carry `critical`, `contained` and `coupled`

#### Scenario: one question, critical first {#verification/FR-1120/S2}
- **GIVEN** a contained SCR with a recommendation, a critical person patch with a recommendation, and a coupled approval with a recommendation
- **WHEN** `mix gatehouse.needs_person --question` runs
- **THEN** the output's first line counts one item of each radius, items 1, 2 and 3 are the patch, the approval and the SCR, each line ends with its id, and the last line is the reply line

#### Scenario: an item without a recommendation is not asked {#verification/FR-1120/S3}
- **GIVEN** an open SCR with no `Recommended:` line, and one person patch with one
- **WHEN** `mix gatehouse.needs_person --question` runs
- **THEN** only the patch is numbered, and the first line says one item needs a recommendation

### Requirement: `verification/FR-1121` - an SCR's status is one of four words and a decision has its author, date and rationale

An SCR under `openspec/changes/*/scr/` of an open change SHALL hold
exactly one `Status:` line whose value is `proposed`, `accepted`,
`rejected` or `superseded`, after mapping through `openspec:
[scr_statuses:]`, a map from a product's own word to one of the four.
An SCR whose status is not `proposed` SHALL hold a `## Decision` section
with a `By:` line, a `Date:` line in `YYYY-MM-DD` form and a non-empty
`Rationale:` line; a `superseded` SCR SHALL also hold a `Superseded-by:`
line naming an SCR path or a change. `mix openspec.check` SHALL report
each SCR that breaks a rule, naming the file, the rule and the fix, and
SHALL report an archived SCR as advisory only. The SCR template SHALL
start with `Status: proposed` and end with the `## Decision` section's
three lines left empty. The person queue's command for an `scr` item
with a recommendation SHALL set `Status: accepted` and write the
decision section with `By: person`, the day's date and `Rationale: as
recommended`.

#### Scenario: the four words pass {#verification/FR-1121/S1}
- **GIVEN** four SCRs, one per status, each non-proposed one with a complete decision section and the superseded one with `Superseded-by:`
- **WHEN** `mix openspec.check` runs
- **THEN** it reports none of them

#### Scenario: an old word fails {#verification/FR-1121/S2}
- **GIVEN** an SCR of an open change saying `Status: decided`
- **WHEN** `mix openspec.check` runs
- **THEN** it reports the file, names the four words, and gives the fix `mix gatehouse.needs_person --migrate`

#### Scenario: a decision without its author {#verification/FR-1121/S3}
- **GIVEN** an SCR saying `Status: accepted` whose `## Decision` section has `Date:` and `Rationale:` lines and no `By:` line
- **WHEN** `mix openspec.check` runs
- **THEN** it reports the file naming the missing `By:` line

#### Scenario: a product's own word {#verification/FR-1121/S4}
- **GIVEN** settings `openspec: [scr_statuses: %{"approved-by-owner" => "accepted"}]` and an SCR whose status line says `approved-by-owner` with a complete decision section
- **WHEN** `mix openspec.check` runs
- **THEN** it reports nothing for the SCR, and the person queue does not list it

#### Scenario: answering through the queue {#verification/FR-1121/S5}
- **GIVEN** an SCR saying `Status: proposed` with a `Recommended:` line
- **WHEN** the command the person queue prints for it runs
- **THEN** the SCR says `Status: accepted`, its decision section holds `By: person`, the day's date and `Rationale: as recommended`, and `mix openspec.check` reports nothing for it

### Requirement: `verification/FR-1122` - one command migrates old statuses, markers and person files

`mix gatehouse.needs_person --migrate` SHALL print each edit it would
make and change nothing; with `--write` it SHALL make them. It SHALL
map an SCR's status: no `Status:` line and no decision to `proposed`;
`decided`, `applied`, or a value starting `accepted` to `accepted`, and
`decided` with a `Decision:` line starting `rejected` to `rejected`;
`withdrawn` to `rejected`. For an SCR it maps out of `proposed` it SHALL
write the decision section from the existing `Decision:` line and
`## Decision` text, taking `By:` from the parenthesis `(<who>,
<date>)` or the `Status:` line and `Date:` from the first ISO date found,
and SHALL list the SCR as `needs a person` when either is missing. It
SHALL move each `.patch` or `.diff` of a change folder outside `person/`
into `person/` with `git mv`, numbered in path order, and rewrite each
reference to its old path in the change's files. It SHALL rewrite each
legacy task marker to `{person: person/<file>}` when its text names a
person file, and SHALL otherwise write a `person/NNN-<slug>.md` action
from the marker's text with `Recommended: none` and list it as `needs a
recommendation`. A second `--write` run SHALL change nothing.

#### Scenario: decided becomes accepted {#verification/FR-1122/S1}
- **GIVEN** an SCR with `Status: decided`, `Decision: accepted as proposed (owner, 2026-11-05); see ## Decision.` and a `## Decision` paragraph
- **WHEN** `mix gatehouse.needs_person --migrate --write` runs
- **THEN** the SCR says `Status: accepted`, and its decision section holds `By: owner`, `Date: 2026-11-05` and a rationale holding the paragraph

#### Scenario: a free-text status {#verification/FR-1122/S2}
- **GIVEN** an SCR whose status line is `Status: accepted by the orchestrator as reviewer, 2026-11-05. Applied to ...`
- **WHEN** the migration writes
- **THEN** it says `Status: accepted` with `By: the orchestrator as reviewer` and `Date: 2026-11-05`

#### Scenario: no status at all {#verification/FR-1122/S3}
- **GIVEN** an SCR with no `Status:` line, no `Decision:` line and no `## Decision` section
- **WHEN** the migration writes
- **THEN** its first line after the title is `Status: proposed`, and nothing else in it changed

#### Scenario: a patch moves with its references {#verification/FR-1122/S4}
- **GIVEN** a change with `patches/gatehouse-brief.patch` named by a `Needs-person:` line under task 4.1
- **WHEN** the migration writes
- **THEN** the patch is at `person/001-gatehouse-brief.patch`, task 4.1 carries `{person: person/001-gatehouse-brief.patch}`, and no file of the change names the old path

#### Scenario: a dry run and a second run {#verification/FR-1122/S5}
- **GIVEN** the tree of S1 to S4 before migration
- **WHEN** the migration runs without `--write`, then with it twice
- **THEN** the dry run lists every edit and changes no file, and the second `--write` run prints no edit and leaves `git status` empty
