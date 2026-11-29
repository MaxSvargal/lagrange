## ADDED Requirements

### Requirement: `testing/FR-1511` - a credo step the preset's planner narrows to the changed files

A gate that names `:credo` SHALL get a step `credo` that runs the project's
`credo` task with `--strict` and the paths its planner gives, and blocks
when that task fails. `Gatehouse.Planner.Diff` SHALL give it the changed
`.ex` and `.exs` files that still exist and lie outside `deps/` and
`_build/`; SHALL run it whole when a changed path is `.credo.exs`; and SHALL
skip it when no changed path is either. `Gatehouse.Planner.Whole` SHALL run
it whole. No preset SHALL add `:credo` by itself.

#### Scenario: the diff's sources are linted, nothing else {#testing/FR-1511/S1}
- **GIVEN** a diff with `lib/a.ex`, `test/b_test.exs`, `deps/x/lib/y.ex`, `_build/z.ex`, `README.md`, `lib/d.heex` and a deleted `lib/c.ex`
- **WHEN** `Gatehouse.Planner.Diff` plans the scope `credo`
- **THEN** it answers `{:run, ["lib/a.ex", "test/b_test.exs"]}`

#### Scenario: a changed credo config lints the whole tree {#testing/FR-1511/S2}
- **GIVEN** a diff with `.credo.exs` and `lib/a.ex`
- **WHEN** `Gatehouse.Planner.Diff` plans the scope `credo`
- **THEN** it answers `{:run, []}`

#### Scenario: a diff without sources skips credo {#testing/FR-1511/S3}
- **GIVEN** a diff with `README.md` and `assets/app.js`
- **WHEN** `Gatehouse.Planner.Diff` plans the scope `credo`
- **THEN** it answers `:skip`

#### Scenario: the step hands the planned paths to credo and blocks on its failure {#testing/FR-1511/S4}
- **GIVEN** a stub `credo` Mix task that records its arguments and fails when one of them is `lib/bad.ex`
- **WHEN** the step `credo` runs with the paths `lib/a.ex` and then `lib/bad.ex`
- **THEN** the stub recorded `--strict lib/a.ex` and `--strict lib/bad.ex`, the first run passes and the second blocks with the fix line naming `mix credo --strict`

#### Scenario: the preset does not add credo {#testing/FR-1511/S5}
- **GIVEN** the preset `:product`
- **WHEN** its precommit and prepush steps are listed
- **THEN** neither holds `credo`
