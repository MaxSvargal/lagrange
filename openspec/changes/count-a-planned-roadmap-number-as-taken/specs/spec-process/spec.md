## ADDED Requirements

### Requirement: `verification/FR-1413` - a change number has one holder, a planned roadmap row included

`mix gatehouse.openspec.ids` and the `openspec.ids.check` step SHALL fail
when one change number is held by more than one change name. A number is
the two or three leading digits of a name shaped `NN-slug`. Its holders
are the directories under the changes directory, the archived changes
without their date, and the name in backticks in the first cell of each
table row of the file the `openspec:` section's `roadmap:` names,
`docs/roadmap.md` by default. A row SHALL NOT be a second holder when an
open or archived change has the row's name. The finding SHALL name every
holder, a row by its path and line. A missing roadmap file holds no row.

#### Scenario: a directory takes a planned row's number {#verification/FR-1413/S1}
- **GIVEN** a roadmap row that plans `233-record-goldens` with no such directory, and an open change `233-extract-engine`
- **WHEN** `mix gatehouse.openspec.ids` runs
- **THEN** it fails naming 233, `233-extract-engine` and the row's path and line

#### Scenario: a row of an existing change is that change {#verification/FR-1413/S2}
- **GIVEN** rows for the open change `12-a` and the archived change `2026-11-01-07-b` under the names `12-a` and `07-b`
- **WHEN** `mix gatehouse.openspec.ids` runs
- **THEN** it reports no change number

#### Scenario: two directories share a number {#verification/FR-1413/S3}
- **GIVEN** an open change `40-a` and an archived change `40-b`
- **WHEN** `mix gatehouse.openspec.ids` runs
- **THEN** it fails naming 40 and both changes

#### Scenario: a product without numbers or a roadmap passes {#verification/FR-1413/S4}
- **GIVEN** changes whose names begin with a word, and no roadmap file
- **WHEN** `mix gatehouse.openspec.ids` runs
- **THEN** it reports no change number

### Requirement: `verification/FR-1414` - a change number is allocated above every planned row

`mix gatehouse.openspec.id_next --change` SHALL print the lowest number
above every number that a holder of `verification/FR-1413` has in the
worktree or on the base branch, a standing reservation has, or a claim on
the shared remote has, padded to the width of the highest. It SHALL
reserve the number under the file and lock of `verification/FR-1105` and
claim it as `verification/FR-1158` claims an id, keyed `change/NNN`;
the reservation SHALL end when a change directory or roadmap row on the
base branch has the number, or when its branch is gone. `--peek` SHALL
reserve nothing. With no numbered change in the tree it SHALL fail and say
that the product does not number its changes.

#### Scenario: a planned row is skipped {#verification/FR-1414/S1}
- **GIVEN** open changes up to `232-a` and a roadmap row that plans `233-b`
- **WHEN** `id_next --change` runs
- **THEN** it prints 234

#### Scenario: two worktrees get two numbers {#verification/FR-1414/S2}
- **GIVEN** two worktrees of one clone whose highest number is 233
- **WHEN** `id_next --change` runs in each
- **THEN** one prints 234 and the other 235

#### Scenario: an unnumbered product is refused {#verification/FR-1414/S3}
- **GIVEN** a tree whose change names begin with a word
- **WHEN** `id_next --change` runs
- **THEN** it exits non-zero and says that the product does not number its changes
