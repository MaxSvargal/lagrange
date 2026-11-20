## ADDED Requirements

### Requirement: `verification/FR-1381` - a change's draft takes its ids from id_next

The `specs` instruction of the `lagrange` schema and the `openspec-propose`
skill SHALL tell the author to take each new requirement id from
`mix gatehouse.openspec.id_next CAPABILITY`, and to claim an id written by
hand with `mix gatehouse.openspec.id_next --claim ID`, before writing it.

#### Scenario: the drafting text names id_next {#verification/FR-1381/S1}
- **GIVEN** the `lagrange` schema and the `openspec-propose` skill the
  package ships
- **WHEN** the `specs` instruction and the skill text are read
- **THEN** each names `mix gatehouse.openspec.id_next` and `--claim`

### Requirement: `verification/FR-1382` - one change's colliding ids move on demand

`mix gatehouse.openspec.renumber CHANGE` SHALL move each requirement id a
`draft` CHANGE adds that another change or a spec also holds to an id it
reserves for the branch through `mix gatehouse.openspec.id_next`'s
reservation, rewriting the id and its scenario ids in every file of CHANGE
and in every file the branch added or changed since its merge base with the
base branch, and printing each move. It SHALL reserve every new id before
writing any file. For a CHANGE past `draft` it SHALL fail naming its status
and `renumber-approved-ids-through-a-proposed-contract`, and write nothing.

#### Scenario: a draft's taken id moves everywhere the branch wrote it {#verification/FR-1382/S1}
- **GIVEN** a branch whose draft change adds `fixture-lane/FR-200` in its
  spec, tasks and proposed contract and in a test, while another change on
  the branch's tree adds the same id
- **WHEN** `mix gatehouse.openspec.renumber` runs for the draft
- **THEN** every one of those files names the new id where it named
  `fixture-lane/FR-200`, a longer id holding it is unchanged, the other
  change is unchanged, the new id is reserved for the branch, and the task
  prints `fixture-lane/FR-200 is now` the new id

#### Scenario: a change past draft is refused {#verification/FR-1382/S2}
- **GIVEN** the same collision with the change `approved`
- **WHEN** the task runs for it
- **THEN** it fails naming `approved` and
  `renumber-approved-ids-through-a-proposed-contract`, and no file changes

#### Scenario: nothing collides {#verification/FR-1382/S3}
- **GIVEN** a draft change whose ids no other change or spec holds
- **WHEN** the task runs for it
- **THEN** it exits 0 saying nothing collides, and no file changes
