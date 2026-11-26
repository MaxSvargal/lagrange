## ADDED Requirements

### Requirement: `coding-loop/FR-1497` - a rehearsal of the committed tree by any change passes the step

When `loop.rehearsal` judges a change whose `rehearsal.txt` is missing or
names another tree, it SHALL pass that change if any `rehearsal.txt` under
`openspec/changes/`, open or archived, records the tree hash of
`packages/lagrange_loop/lib` being committed, and SHALL name the change whose
record it used. It SHALL fail as `coding-loop/FR-246` says when no record
names that tree.

#### Scenario: another change's rehearsal of the same tree passes {#coding-loop/FR-1497/S1}
- **GIVEN** a branch of change `c` with no `rehearsal.txt`, and change `d` whose `rehearsal.txt` records the tree being committed
- **WHEN** `precommit` runs
- **THEN** `loop.rehearsal` passes and names `d`

#### Scenario: no record of the tree still fails {#coding-loop/FR-1497/S2}
- **GIVEN** the same branch where `d` records another tree
- **WHEN** `precommit` runs
- **THEN** `loop.rehearsal` fails naming `mix lagrange.loop rehearse c`
