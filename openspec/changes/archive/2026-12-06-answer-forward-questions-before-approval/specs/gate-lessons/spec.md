## MODIFIED Requirements

### Requirement: `verification/FR-1018` — a proposal's citations resolve

For each change created on or after this requirement's archive date, `mix openspec.check` SHALL resolve every backticked `path:line` citation in `proposal.md` and `design.md`, where the path holds a `.` before an extension or a `/`, so a citation of an extensionless file is resolved too. A path SHALL resolve as written from the root, or by a basename only one tracked file has. A missing file, an ambiguous basename, or a line past the file's end SHALL fail. A citation written `<repo>@<sha>:<path>:<line>` SHALL NOT be resolved. A Why with no citation, no cross-repository citation and no reference to a `## Evidence` section in the design SHALL fail.

#### Scenario: a line past the end {#verification/FR-1018/S1}
- **GIVEN** a new change citing `catches.ex:900` and `catches.ex` has fewer lines
- **WHEN** `mix openspec.check` runs
- **THEN** it fails naming the citation and the file's length

#### Scenario: an ambiguous basename {#verification/FR-1018/S2}
- **GIVEN** a new change citing `mix.exs:3`
- **WHEN** `mix openspec.check` runs
- **THEN** it fails and asks for a longer path

#### Scenario: a citation to another repository {#verification/FR-1018/S3}
- **GIVEN** a new change citing `axonn@13b01a9ef:ops/host/deploy.sh:179`
- **WHEN** `mix openspec.check` runs
- **THEN** the citation is not resolved and does not fail

#### Scenario: a Why that cites nothing {#verification/FR-1018/S4}
- **GIVEN** a new change whose Why has no citation and whose design has no Evidence section
- **WHEN** `mix openspec.check` runs
- **THEN** it fails naming the change

#### Scenario: an extensionless path is resolved {#verification/FR-1018/S5}
- **GIVEN** a tracked file `ops/bin/run-gate` of 20 lines and a new change whose Why cites `ops/bin/run-gate:30` and `ops/bin/run-gate:12`
- **WHEN** `mix openspec.check` runs
- **THEN** it fails once, naming `ops/bin/run-gate:30` and the file's 20 lines, and the Why counts as citing a file
