## ADDED Requirements

### Requirement: `gates/FR-1584` - a run stopped by its environment records no red

A gate run that exits 75, or exits non-zero with no failed step, SHALL be
recorded in `verdicts.jsonl` with `status` `environment`, the `kind` its
output names (else `runner`; `deps` for a dependency that did not compile, with no failed step of the tree's own code) and its log, and SHALL never be recorded as
`failed`. The commit hook SHALL not refuse a commit whose parent tree's
last row is `environment`; it SHALL print that the tree has no verdict and
the kind. The plugin's background gate SHALL run such a tree once more
when the kind is not `disk`, and the later row SHALL decide.

#### Scenario: an exit 75 with no failed step does not refuse the next commit {#gates/FR-1584/S1}
- **GIVEN** a stub `mix gatehouse.run precommit` that prints `environment: heavy_run` and exits 75 with no failed step
- **WHEN** the background gate judges commit C, and a commit on top of C is made
- **THEN** the row for C's tree has `status` `environment` and `kind` `heavy_run`, the new commit is not refused, and the hook's output names the kind

#### Scenario: a failed step is still a red {#gates/FR-1584/S2}
- **GIVEN** a stub run that reports the failed step `format` and exits 1
- **WHEN** the background gate judges commit C
- **THEN** the row has `status` `failed` naming `format`, and a commit on top is refused

#### Scenario: a dependency that did not compile is an environment row {#gates/FR-1584/S3}
- **GIVEN** a stub run that exits 1 and prints only the finding `could not compile dependency :phoenix_live_dashboard`, with no failed step of the tree's own code
- **WHEN** the background gate judges commit C, and a commit on top of C is made
- **THEN** the row for C's tree has `status` `environment` and `kind` `deps`, and the new commit is not refused, so no `git commit --amend` is needed to pass

#### Scenario: a named failing test stays a red {#gates/FR-1584/S4}
- **GIVEN** a stub run that reports the failed step `test` naming a liveness test and exits 1
- **WHEN** the background gate judges commit C
- **THEN** the row has `status` `failed` naming a liveness test, and a commit on top is refused
