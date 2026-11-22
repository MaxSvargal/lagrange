## ADDED Requirements

### Requirement: `verification/FR-1389` - a test edit the change declares is reviewed, not refused

A test file SHALL be declared by a change when, in the change as the
base holds it, a task's text names the file's path or a glob that
matches it, the change's `contract.yaml` names the file as a scenario's
`test:`, or the change's `.openspec.yaml` lists a glob under
`test_edits:` that matches it. For an agent's diff whose change is named
by a `Change:` trailer of its commits or by its branch
`loop/<change>/<run>`, a `TestIntegrity` finding on a declared file SHALL
be reported and SHALL NOT block, and SHALL open the review item of
`verification/FR-1044` as a `Test-Rewrite:` trailer naming the task
would. The declaration SHALL be read from the base only, never from the
diff under check.

#### Scenario: a task that shortens a test setup passes {#verification/FR-1389/S1}
- **GIVEN** a change on the base whose task 3.4 names `test/support/resource_case.ex` and an agent diff of that change that removes assertion lines from it with no `lib/` change
- **WHEN** the `test_integrity` step runs
- **THEN** the step reports the finding, exits 0, and one review item names the file and task 3.4

#### Scenario: a contract scenario's test file is declared {#verification/FR-1389/S2}
- **GIVEN** a change whose `contract.yaml` names `test/layer_test.exs` as a scenario's `test:`, and an agent diff of it that rewrites that file with no `lib/` change
- **WHEN** the `test_integrity` step runs
- **THEN** the finding is reported, not blocking

#### Scenario: a declaration written in the diff declares nothing {#verification/FR-1389/S3}
- **GIVEN** an agent diff that adds `test/x_test.exs` to the change's `tasks.md` and removes assertions from `test/x_test.exs`
- **WHEN** the `test_integrity` step runs
- **THEN** the finding blocks, since the base's change does not name the file

### Requirement: `verification/FR-1390` - undeclared weakening still blocks and says how to declare

A `TestIntegrity` finding on a test file the diff's change does not
declare SHALL block an agent as `verification/FR-1002` says, and the
finding SHALL name the file and the declaration that would cover it (a
task naming the path, or `test_edits:`). A diff whose change cannot be
read SHALL be judged as `verification/FR-1002` says.

#### Scenario: a file outside the declaration blocks {#verification/FR-1390/S1}
- **GIVEN** a change that declares `test/a_test.exs`, and an agent diff of it that removes assertions from `test/a_test.exs` and from `test/b_test.exs`
- **WHEN** the `test_integrity` step runs
- **THEN** the step blocks on `test/b_test.exs` alone and names `test_edits:` as the way to declare it

#### Scenario: no change to read is today's rule {#verification/FR-1390/S2}
- **GIVEN** an agent diff on a branch with no `Change:` trailer and no `loop/` name that removes assertions from a test file
- **WHEN** the `test_integrity` step runs
- **THEN** the step blocks as `verification/FR-1002/S1` says
