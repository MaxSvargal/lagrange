## ADDED Requirements

### Requirement: `verification/FR-12277` - the readonly step judges a path commit by commit

Beside `verification/FR-9121` and `verification/FR-9202`, the `readonly` step SHALL pass a read-only path that the working tree leaves as committed when each first-parent commit since the fork that changed it is either a person's commit that opens the path or an archive commit whose content of the path equals the archive replayed on that commit's parent. One commit that is neither SHALL leave the path refused.

#### Scenario: an archive after a person's approval passes {#verification/FR-12277/S1}
- **GIVEN** a branch where a person's commit changed the `contract.yaml` of change c, and a later commit archived c
- **WHEN** the readonly step runs as an agent
- **THEN** it passes

#### Scenario: an agent's commit before the archive is still refused {#verification/FR-12277/S2}
- **GIVEN** the branch of S1, with the commit before the archive made by an agent
- **WHEN** the readonly step runs as an agent
- **THEN** it reports the `contract.yaml`

#### Scenario: two archives that write one spec pass {#verification/FR-12277/S3}
- **GIVEN** a branch with two archive commits that each write the same living spec
- **WHEN** the readonly step runs as an agent
- **THEN** it passes
