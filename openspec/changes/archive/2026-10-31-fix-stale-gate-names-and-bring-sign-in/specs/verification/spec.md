## MODIFIED Requirements

### Requirement: `verification/FR-025` — a killed mutant is recorded under its task

`mix mutate --record <change>/<task>` SHALL write, under task `<task>` of
`openspec/changes/<change>/tasks.md`, the two-line record that
the record gate of the project running `mix mutate` reads (Axonn's
`mix mutants.check`): `Fault-injection: <file> -- <the mutant>` and
`Caught-by: <test file>:<line> -- <test name>`, taken from a `killed`
mutant of the run (the first by file and line, or the one `--mutant <id>`
names). A task that already has a record SHALL have it replaced, and no
other line of the file SHALL change. A `survived`, `uncovered`, `invalid`
or `timeout` mutant SHALL NOT be written as caught, and an unknown task
SHALL leave the file unchanged; both SHALL say why.

#### Scenario: the record passes the record gate {#verification/FR-025/S1}
- **WHEN** a ticked task with no record is recorded from a killed mutant
- **THEN** that record gate's parser finds nothing wrong with that task, and the record names the mutated file and the killing test's file and line

#### Scenario: recording again replaces {#verification/FR-025/S2}
- **WHEN** the same task is recorded twice
- **THEN** it holds one `Fault-injection:` and one `Caught-by:` line, and every other task is unchanged

#### Scenario: a survivor is never recorded as caught {#verification/FR-025/S3}
- **WHEN** a record is asked from a survivor, or for a task the file does not hold
- **THEN** the file is unchanged and the task says why

### Requirement: `verification/FR-026` — a survivor is accepted with a reason or becomes a task

`mix mutate --accept <mutant-id> --reason <text> --record <change>/<task>`
SHALL write, under that task, `Survivor-accepted: <file>:<line> -- <the
mutant> -- <reason>`. An empty or blank reason SHALL write nothing. The
line SHALL NOT count as a fault-injection record and SHALL NOT change what
the record gate (Axonn's `mix mutants.check`) reports. `mix mutate --to-task <change> --mutant <id>`
SHALL append an open task to that change's `tasks.md`, under a
`Survivors` section created if absent, naming the survivor's line.

#### Scenario: acceptance needs a reason {#verification/FR-026/S1}
- **WHEN** a survivor is accepted under a task, first with a blank reason and then with one
- **THEN** the blank one writes nothing; the second writes one line naming the file and line, the operator and the reason, and the record gate's findings are unchanged

#### Scenario: a survivor becomes an open task {#verification/FR-026/S2}
- **WHEN** a survivor is turned into a task
- **THEN** the file gains one open task naming the survivor's file, line and operator, and the record gate finds nothing wrong with it

### Requirement: `verification/FR-041` — a file under the cap needs no row

The design gate of a project with a design system (Axonn's `mix design.lint`)
SHALL read a per-file ceiling. That ceiling SHALL declare an absolute cap for each measured field.
A file whose every measure is at or under the cap SHALL pass with no row
and SHALL NOT have one. A file over a cap SHALL have a row; a measure over
its row SHALL be reported (`testing/FR-059`) and SHALL NOT fail the gate.
`--write` SHALL lower every row to the measured value and SHALL delete every
row the cap makes needless.

#### Scenario: a small file passes without a row {#verification/FR-041/S1}
- **WHEN** a new studio component under every cap is added with no ceiling row
- **THEN** the design gate passes

#### Scenario: a needless row is deleted by --write {#verification/FR-041/S2}
- **WHEN** a ceiling row exists for a file under every cap and the design gate runs with `--write`
- **THEN** the row is gone and no other row's value rose

#### Scenario: a large file over its row fails {#verification/FR-041/S3}
- **WHEN** a file over the line cap grows past its row
- **THEN** the design gate prints the file, the row and the measured value as a finding and does not fail on it

### Requirement: `verification/FR-055` — a generated skill that lags its usage rules fails the gate

`precommit` SHALL run `mix usage_rules.sync --check` whenever the diff
touches a path that can change a skill `usage_rules.sync` generates: the
root `mix.exs` or `mix.lock`, a `packages/*/usage-rules.md`, a file under
`packages/*/usage-rules/`, a mix task under `packages/*/lib/mix/tasks/`,
or a file under `.claude/skills/`. `prepush` SHALL run it on every push.
The step SHALL fail when the sync would change any file, and its fix
SHALL be `mix usage_rules.sync --yes`, which `mix fix` runs.

#### Scenario: a package rule edited without a resync fails {#verification/FR-055/S1}
- **WHEN** a line is added to `packages/lagrange_resource/usage-rules.md` and the skills are not resynced
- **THEN** `precommit` fails on the `usage_rules` step and names `mix usage_rules.sync --yes` as its fix

#### Scenario: an unrelated diff skips the step {#verification/FR-055/S2}
- **WHEN** the diff touches only `apps/axonn/lib/axonn/webhooks/`
- **THEN** the `usage_rules` step reports itself unaffected and does not run

#### Scenario: a hand edit to a managed skill fails {#verification/FR-055/S3}
- **WHEN** a line inside the managed section of `.claude/skills/lagrange-framework/SKILL.md` is changed by hand
- **THEN** the `usage_rules` step fails
