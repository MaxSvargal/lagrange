## ADDED Requirements

### Requirement: `verification/FR-9202` - an archive commit passes the readonly step as the archive tool's act

Beside `verification/FR-9155`, the `readonly` step SHALL pass a read-only path that exactly one first-parent commit since the fork changed, and the working tree leaves unchanged, when that commit deletes a change directory and the path's content in it equals what `Gatehouse.OpenSpec.Archive` writes archiving those changes over the commit's parent. A path another commit also changed, or whose content differs from the replayed archive, SHALL be judged as before.

#### Scenario: an archive of files the branch added passes {#verification/FR-9202/S1}
- **GIVEN** read-only `openspec/specs/**` and `openspec/changes/archive/*/contract/**`, and a branch that added `contract/c_test.exs` to change c before a commit archiving c
- **WHEN** the readonly step runs as an agent
- **THEN** it passes

#### Scenario: any other edit in those paths is still refused {#verification/FR-9202/S2}
- **GIVEN** the branch of S1, with the archived `contract/c_test.exs` edited in the archive commit, or in a commit after it
- **WHEN** the readonly step runs as an agent
- **THEN** it reports the archived `contract/c_test.exs` each time
