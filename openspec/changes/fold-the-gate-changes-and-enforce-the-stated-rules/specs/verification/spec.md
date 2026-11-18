## ADDED Requirements

### Requirement: `verification/FR-1337` - the platform configures the mechanisms its rules name

The platform's own repository SHALL configure `readonly:` with
`openspec/specs/**`, `openspec/changes/*/contract.yaml`,
`openspec/principles.md` and the packaged principles template, and
`openspec: [tick_requires:]` with `Fault-injection:` and `Caught-by:`.
The plugin's hook file SHALL register the contract guard for every tool
that writes a file, and the repository's own agent settings SHALL register
no hook the plugin also registers.

#### Scenario: an agent's spec edit is refused at commit {#verification/FR-1337/S1}
- **GIVEN** the platform repository and an agent actor whose staged diff edits `openspec/specs/gates/spec.md`
- **WHEN** the `readonly` step runs
- **THEN** it fails naming the path and the glob `openspec/specs/**`

#### Scenario: a person's spec edit is reported {#verification/FR-1337/S2}
- **GIVEN** the same diff under a person actor
- **WHEN** the `readonly` step runs
- **THEN** it passes with a warning naming the path

#### Scenario: a tick without its evidence lines is refused {#verification/FR-1337/S3}
- **GIVEN** an agent's diff that ticks a task with no `{no-behavior: ...}` marker and no indented `Fault-injection:` and `Caught-by:` lines
- **WHEN** the `task_ledger` step runs
- **THEN** it fails naming the task and both missing lines

#### Scenario: a product gets the contract guard from the plugin {#verification/FR-1337/S4}
- **GIVEN** the plugin's hook file and a repository whose own settings register no hook
- **WHEN** an agent's `Edit` targets `openspec/changes/x/contract.yaml`
- **THEN** the plugin's hook refuses it with exit 2, and the platform repository's own settings name no `PreToolUse` hook

### Requirement: `verification/FR-1338` - no new gate mechanism outside its owner change

The framework gate SHALL fail an agent's diff that adds a field to the gate
step structure, a read of a new environment variable named `GATEHOUSE_*`
or `LAGRANGE_*` in package or framework code, or a new file under the
framework's baselines directory, unless a commit of the range names an
owner change of the step's list in its `Change:` trailer or the diff edits
that owner's change directory. The same finding SHALL be reported, not
blocking, for any other actor.

#### Scenario: a new environment switch outside the owners fails {#verification/FR-1338/S1}
- **GIVEN** an agent's diff adding `System.get_env("GATEHOUSE_NEW_KNOB")` to `packages/gatehouse/lib/gatehouse/gates.ex`, the base reading that name nowhere, and no owner named
- **WHEN** the `mechanism_freeze` step runs
- **THEN** it fails naming the file, the variable and the owner list

#### Scenario: the owner change may add it {#verification/FR-1338/S2}
- **GIVEN** the same diff in a commit carrying `Change: declare-gatehouse-settings-in-one-schema`
- **WHEN** the step runs
- **THEN** it passes

#### Scenario: a new step field or baseline file fails {#verification/FR-1338/S3}
- **GIVEN** an agent's diff that adds `budget: nil` to the step `defstruct` and a new file `ops/baselines/new.tsv`, with no owner named
- **WHEN** the step runs
- **THEN** it fails with one finding for the field and one for the file

#### Scenario: an existing variable read in a new place passes {#verification/FR-1338/S4}
- **GIVEN** an agent's diff adding a read of `GATEHOUSE_ACTOR`, which the base already reads
- **WHEN** the step runs
- **THEN** it passes
