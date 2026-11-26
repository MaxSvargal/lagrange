## ADDED Requirements

### Requirement: `verification/FR-1417` - an approved change's citation is read at its approval when the tree moved on

For a citation of a change whose status is `approved` or `in-progress` that `verification/FR-1018` would fail on the current tree, `mix openspec.check` SHALL resolve it in the tree of the commit that set that change's status to `approved`. A citation that resolves there SHALL be reported as a warning naming the citation, the approval commit and the change, and SHALL NOT fail the check. A citation that resolves in neither tree, or whose approval commit cannot be found, SHALL fail as before. A draft's citation SHALL be resolved on the current tree only.

#### Scenario: a moved file is a warning {#verification/FR-1417/S1}
- **GIVEN** an approved change that cites `a.ex:5`, approved by a commit that holds `a.ex`, and a tree where `a.ex` was moved to `b.ex`
- **WHEN** `mix openspec.check` runs
- **THEN** the citation step warns, naming `a.ex:5` and the approval commit, and the check passes

#### Scenario: a citation that never resolved still fails {#verification/FR-1417/S2}
- **GIVEN** an approved change that cites `c.ex:900` where `c.ex` has ten lines in both trees
- **WHEN** the check runs
- **THEN** it fails naming the citation

#### Scenario: a draft is judged on the tree {#verification/FR-1417/S3}
- **GIVEN** a draft that cites `a.ex:5` after `a.ex` was moved
- **WHEN** the check runs
- **THEN** it fails naming the citation

### Requirement: `verification/FR-1418` - a draft's citations are pinned by command

`mix gatehouse.openspec.citations --pin CHANGE` SHALL rewrite each `path:line` citation of the named draft that the current tree resolves to `<name>@<sha>:<path>:<line>`, `<sha>` the revision of HEAD and `<name>` the repository's name, and leave other text unchanged. It SHALL refuse a change whose status is not `draft`, and SHALL refuse when a cited file has uncommitted changes.

#### Scenario: the citation is pinned once {#verification/FR-1418/S1}
- **GIVEN** a draft that cites `a.ex:5`, HEAD at `abc1234`
- **WHEN** the command runs twice
- **THEN** the file cites `lagrange@abc1234:a.ex:5` after the first run and is unchanged after the second, and the citations step passes after `a.ex` is deleted

#### Scenario: an approved change is refused {#verification/FR-1418/S2}
- **GIVEN** a change with status `approved` that cites `a.ex:5`
- **WHEN** the command runs on it
- **THEN** it exits non-zero, naming the status, and writes nothing
