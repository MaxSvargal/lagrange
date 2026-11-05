Freeze reason: each requirement here replaces several steps or a
hand-written checker with one, and the change lowers the step count from
52 to 30.

## ADDED Requirements

### Requirement: `testing/FR-1051` - the gate list holds a step budget

The gate configuration SHALL state a step budget. `mix gates.check`
SHALL fail when the steps of precommit, prepush and openspec.check
together exceed it, naming the budget, the count and the steps added
since the count last met it.

#### Scenario: one step over budget {#testing/FR-1051/S1}
- **GIVEN** a gate configuration with a budget of 30 and 30 steps
- **WHEN** a step is added and `mix gates.check` runs
- **THEN** it fails, naming the budget 30, the count 31 and the added step

#### Scenario: a step replaced {#testing/FR-1051/S2}
- **GIVEN** the configuration of S1 at 30 steps
- **WHEN** one step is removed and another added, and `mix gates.check` runs
- **THEN** it passes

### Requirement: `testing/FR-1052` - a gate run prints only what changed

A gate run SHALL print each failed step with its first finding, each
step whose outcome or finding changed since the last recorded run on the
same tree, and one summary line naming the full log's path. A `warned`
step with an unchanged finding SHALL print nothing beyond its count in
the summary. Output asked for with `--json` SHALL be exempt from the
quiet filter and from the size limit: it SHALL print every step's result
with all its findings, since a program parses it.

#### Scenario: an unchanged warning {#testing/FR-1052/S1}
- **GIVEN** a recorded run where `docs.rules` was `warned` with one finding, and no file it reads has changed
- **WHEN** `mix precommit` runs and passes
- **THEN** its standard output is under 2 KB, does not hold the finding's text, and its summary line counts one unchanged warning and names the log file that holds it

#### Scenario: a new failure {#testing/FR-1052/S2}
- **GIVEN** the tree of S1 with a format error added to one file
- **WHEN** `mix precommit` runs
- **THEN** its output names the `format` step and the file, and still omits the unchanged warning

#### Scenario: JSON output keeps every finding {#testing/FR-1052/S3}
- **GIVEN** the tree of S1
- **WHEN** `mix gatehouse.run precommit --json` runs
- **THEN** it prints a JSON line for every step, the `docs.rules` line holds the unchanged finding, and no size limit applies

### Requirement: `testing/FR-1031` - per-file Elixir AST rules run as Credo checks

Each source rule that reads one Elixir file's AST and nothing else, and
each complexity limit, SHALL be a Credo check, run by one `credo` gate
step. A finding SHALL keep the rule's message and requirement id. A
product SHALL be able to enable a framework rule from its `.credo.exs`.
Shell rules, Markdown doc rules, rules that judge only the lines a diff
adds and rules that compare with the base ref SHALL stay
`Gatehouse.SourceRules` modules run by the `source_rules` step, and a
product SHALL still be able to add its own rule module there.

#### Scenario: a source rule finding {#testing/FR-1031/S1}
- **GIVEN** a fixture package file with a raw `Repo` call that a `Gatehouse.SourceRules.AshWay` rule refuses on `main`
- **WHEN** the `credo` step runs
- **THEN** it fails with the same message and requirement id the source rule prints on `main`, naming the file and line

#### Scenario: a function over its length limit {#testing/FR-1031/S2}
- **GIVEN** a fixture function one line over its package's complexity limit
- **WHEN** the `credo` step runs
- **THEN** it fails, naming the function, its length and the limit

#### Scenario: a rule over added lines stays a source rule {#testing/FR-1031/S3}
- **GIVEN** a fixture test file with an added line that a `Gatehouse.SourceRules.TestHygiene` row refuses, and a fixture product rule module listed under `source_rules:` in its `.gatehouse.exs`
- **WHEN** `mix precommit` runs
- **THEN** the `source_rules` step fails on the added line and runs the product's rule, and the `credo` step reports neither

### Requirement: `testing/FR-1032` - a product's gates come from a preset

`use Gatehouse.Preset, :product` in a `.gatehouse.exs` SHALL give the
standard product steps. The file SHALL hold only deviations: steps
skipped with a reason, steps added and options changed.

#### Scenario: a preset with one skip {#testing/FR-1032/S1}
- **GIVEN** a fixture product whose `.gatehouse.exs` is `use Gatehouse.Preset, :product` and `skip: [sobelow: "no web endpoint"]`
- **WHEN** `mix precommit --dry-run` lists its steps
- **THEN** the list equals the preset's steps without `sobelow`, and the skip reason is printed once

#### Scenario: a skip without a reason {#testing/FR-1032/S2}
- **GIVEN** the fixture of S1 with `skip: [:sobelow]`
- **WHEN** `mix precommit` runs
- **THEN** it fails before any step, naming `sobelow` and asking for a reason
