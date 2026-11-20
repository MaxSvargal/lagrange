## MODIFIED Requirements

### Requirement: `testing/FR-1033` - the commit gate runs beside the agent

A commit in a gated checkout SHALL be made without waiting for the
gate. The gate SHALL run on the new commit in the background and record
a verdict keyed by the commit's tree hash, in the one record the
hand-back and the land step also read. A further commit on top of a
commit whose verdict is red SHALL be refused, naming the red commit, its
failed steps and the first finding of each. The `readonly`,
`test_integrity` and contract guards SHALL still run before the commit
with `GATEHOUSE_ACTOR` set. When the coding loop drives the session, the
background gate SHALL NOT start, since the loop runs the gate itself.

#### Scenario: a commit returns at once {#testing/FR-1033/S1}
- **GIVEN** a fixture checkout with the plugin's hooks and a gate whose one step waits until the test releases it
- **WHEN** an agent runs `git commit`
- **THEN** `git commit` returns and the commit exists while the step still waits, with no verdict recorded for it; once the step is released, a verdict for that commit is recorded as `ok`

#### Scenario: committing over a red verdict {#testing/FR-1033/S2}
- **GIVEN** the checkout of S1 whose last commit's recorded verdict failed `format` on `lib/a.ex`
- **WHEN** the agent runs `git commit` again
- **THEN** the hook refuses it, naming the red commit, `format` and `lib/a.ex`

#### Scenario: a guard still runs first {#testing/FR-1033/S3}
- **GIVEN** the checkout of S1 and a staged edit to a file a `readonly` row protects
- **WHEN** the agent runs `git commit`
- **THEN** no commit is made, the refusal names the file and `readonly`, and the step saw `GATEHOUSE_ACTOR=agent`

#### Scenario: the loop drives the session {#testing/FR-1033/S4}
- **GIVEN** the checkout of S1 with `GATEHOUSE_LOOP` set in the session's environment
- **WHEN** the agent runs `git commit`
- **THEN** the commit is made, and no background gate starts for it
