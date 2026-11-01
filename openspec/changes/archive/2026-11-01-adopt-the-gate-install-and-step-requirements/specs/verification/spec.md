## ADDED Requirements

### Requirement: `verification/FR-081` — the gate tools install into a Mix project the platform did not generate

The gate package SHALL provide an installer that, run in any Mix project,
writes a gate config with the default steps, the `precommit` and
`prepush` aliases, the bookkeeping merge driver and a `.gitattributes`
line for every bookkeeping file it writes. After installing, the
project's precommit SHALL pass on its unchanged tree and SHALL fail on a
planted defect, naming the file and the fix. The OpenSpec checks SHALL be
added by their own installer only when the project has an OpenSpec tree.

#### Scenario: a fresh Phoenix project gets working gates {#verification/FR-081/S1}
- **GIVEN** a new Phoenix project with no gate config
- **WHEN** the installer runs and then precommit runs
- **THEN** precommit passes, and every bookkeeping glob in the config has a merge line

#### Scenario: a planted defect fails with its fix {#verification/FR-081/S2}
- **GIVEN** the installed project with an unformatted file
- **WHEN** precommit runs
- **THEN** it fails naming the file and the command that fixes it

### Requirement: `verification/FR-082` — every gate step runs alone with a stable exit contract

Each configured step SHALL be runnable on its own by name. It SHALL exit
zero when it passes or only reports, and non-zero when it blocks. With
the JSON format it SHALL print each finding with file, line, message, fix
and whether it blocks. The package SHALL ship a runner config for
ex_check, lefthook and pre-commit that calls the steps this way.

#### Scenario: a reported finding exits zero {#verification/FR-082/S1}
- **WHEN** a non-blocking step with a finding runs alone with the JSON format
- **THEN** it exits zero and prints the finding with `blocks: false`

#### Scenario: a blocking finding exits non-zero {#verification/FR-082/S2}
- **WHEN** a blocking step with a finding runs alone
- **THEN** it exits non-zero and prints the finding with its fix

#### Scenario: a shipped runner config runs the steps {#verification/FR-082/S3}
- **GIVEN** the installed project with the shipped lefthook config
- **WHEN** lefthook runs its pre-commit hook over a blocking defect
- **THEN** the hook fails with the step's message and fix
