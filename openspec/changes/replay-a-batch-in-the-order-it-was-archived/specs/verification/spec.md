## ADDED Requirements

### Requirement: `verification/FR-10637` - a batch of archives is replayed in the order that wrote its specs

When the `readonly` step replays more than one archive (`verification/FR-9155`, `verification/FR-9202`), it SHALL take
their order from their deltas and from the specs the diff holds, and not from their names: a change that adds a
requirement, or renames one to a title, before a change that modifies, removes or renames that title; a change that
modifies a requirement before the one that removes or renames it; of the changes that write one requirement, the one
whose text the spec holds last; and changes that added requirements in the order the spec holds those. The order SHALL
decide only which replay is compared: a path whose content differs from the replay SHALL stay a finding.

#### Scenario: a batch of changes open on the base {#verification/FR-10637/S1}
- **GIVEN** read-only `openspec/specs/**` and five changes on the base, archived out of name order: two add a requirement each, two modify one and the same requirement, and one modifies a requirement another of them adds
- **WHEN** the readonly step runs as an agent on the staged batch, and on its commit
- **THEN** it passes both times, and names the spec when one more line of it is changed

#### Scenario: a batch of changes opened on the branch {#verification/FR-10637/S2}
- **GIVEN** the batch of S1, its changes opened by a commit of the branch
- **WHEN** the readonly step runs as an agent on the staged batch, and on its commit
- **THEN** it passes both times, and names the spec when one more line of it is changed

## MODIFIED Requirements

### Requirement: `verification/FR-9202` - an archive commit passes the readonly step as the archive tool's act

Beside `verification/FR-9155`, the `readonly` step SHALL pass a read-only path that exactly one first-parent commit since the fork changed, and the working tree leaves unchanged, when that commit archives a change and the path's content in it equals what `Gatehouse.OpenSpec.Archive` writes archiving the commit's changes over its parent. A commit archives a change when the parent holds the change's directory open, and the commit no longer does and holds a dated archive directory of it that the parent lacks; a file the commit deletes or renames in a change that stays open SHALL NOT count that change as archived. A path another commit also changed, or whose content differs from the replayed archive, SHALL be judged as before.

#### Scenario: an archive of files the branch added passes {#verification/FR-9202/S1}
- **GIVEN** read-only `openspec/specs/**` and `openspec/changes/archive/*/contract/**`, and a branch that added `contract/c_test.exs` to change c before a commit archiving c
- **WHEN** the readonly step runs as an agent
- **THEN** it passes

#### Scenario: any other edit in those paths is still refused {#verification/FR-9202/S2}
- **GIVEN** the branch of S1, with the archived `contract/c_test.exs` edited in the archive commit, or in a commit after it
- **WHEN** the readonly step runs as an agent
- **THEN** it reports the archived `contract/c_test.exs` each time

#### Scenario: a file deleted in a change that stays open {#verification/FR-9202/S3}
- **GIVEN** read-only `openspec/specs/**`, and a commit that archives change c and deletes `notes.md` of change d, whose delta adds to the same spec
- **WHEN** the readonly step runs as an agent
- **THEN** it replays the archive of c alone and passes
