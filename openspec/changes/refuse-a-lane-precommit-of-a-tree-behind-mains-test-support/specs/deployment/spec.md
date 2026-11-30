## ADDED Requirements

### Requirement: `deployment/FR-1607` - a repository row names the files that make a tree gate-relevant

A repository row of the inventory MAY carry `gate_relevant: [GLOB, ...]` and `behind: refuse|merge` (default `refuse`). The host role SHALL write them to the row's lane-gate settings as `LANE_GATE_RELEVANT` and `LANE_GATE_BEHIND`. A row without `gate_relevant` SHALL leave the entry's behaviour unchanged.

#### Scenario: the settings carry the globs {#deployment/FR-1607/S1}
- **GIVEN** a row with `gate_relevant: [test/support/**, config/test.exs]`
- **WHEN** the role renders the lane-gate settings
- **THEN** `LANE_GATE_RELEVANT` holds both globs and `LANE_GATE_BEHIND` is `refuse`

#### Scenario: no key changes nothing {#deployment/FR-1607/S2}
- **GIVEN** a row without `gate_relevant`
- **WHEN** the role renders
- **THEN** neither variable is written

### Requirement: `deployment/FR-1608` - a precommit of a tree behind main in gate-relevant files is refused with the commits

For a `precommit` or `precommit-step:*` run of a row with `LANE_GATE_RELEVANT`, after the bundle's tree is probed and before a seat is taken, the entry SHALL list the commits of the mirror's main after the merge base with the bundled commit that changed a file matching a glob. With none, the run SHALL go on. With one or more and `LANE_GATE_BEHIND=refuse`, the entry SHALL exit 2, start no unit and print a line naming up to ten of them as short sha and subject, and the merge command. With `merge`, the entry SHALL run the gate on a scratch merge of main into the bundled commit, SHALL print that the verdict belongs to the merged tree, and SHALL NOT record a verdict for the lane's tree. A merge conflict SHALL end the run with exit 2 and the conflicting paths.

#### Scenario: a tree missing a fix is refused {#deployment/FR-1608/S1}
- **GIVEN** a mirror whose main holds a commit changing `config/test.exs` after the bundle's merge base, and a row with `gate_relevant: [config/test.exs]`
- **WHEN** a `precommit` bundle arrives with a seat free
- **THEN** the entry exits 2, starts no unit and the line holds that commit's short sha and subject

#### Scenario: a tree that holds the fix runs {#deployment/FR-1608/S2}
- **GIVEN** the same mirror and a bundle whose history contains that commit
- **WHEN** a `precommit` bundle arrives
- **THEN** the entry takes a seat and runs as before

#### Scenario: main changed other files only {#deployment/FR-1608/S3}
- **GIVEN** main commits after the merge base that touch no listed file
- **WHEN** a `precommit` bundle arrives
- **THEN** the run is not refused

#### Scenario: merge mode runs the merge and records no lane verdict {#deployment/FR-1608/S4}
- **GIVEN** the S1 mirror and a row with `behind: merge`
- **WHEN** a `precommit` bundle arrives
- **THEN** the gate runs on the merge, the output says the verdict belongs to the merged tree, and no verdict is recorded for the bundle's tree
