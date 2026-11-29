## ADDED Requirements

### Requirement: `verification/FR-1596` - a test edit the commit's approved task owns passes

A test file SHALL be owned by task T of change C when C is approved on
the base and, in C as the base holds it, T's text names the file's path
or a glob that matches it, or T names a scenario id whose `test:` in C's
`contract.yaml` or `proposed/contract.yaml` is the file, or C's
`.openspec.yaml` lists a glob under `test_edits:` that matches it. For an
agent's diff, a `TestIntegrity` finding on file F that is not a loss of
assertion lines nor a deleted file SHALL be reported and SHALL NOT block
when every commit between F's measuring origin and HEAD that touched F,
and the commit being made, carries `Change: C` and `Task: T` of a task
that owns F. `mix gatehouse.openspec.task_commit`, the `commit-msg` hook
and the gate over the lane's commits SHALL apply this rule; the
PreToolUse guard, which has no message, SHALL report a finding on a file
some approved task on the base owns and leave its decision to the
`commit-msg` hook. Ownership SHALL be read from the base only.

#### Scenario: a rewrite the task names passes {#verification/FR-1596/S1}
- **GIVEN** approved change C on the base whose task 2.1 names `test/slot_test.exs`, and an agent commit with trailers `Change: C` and `Task: 2.1` that changes two lines of `test/slot_test.exs`, keeps every assertion line and changes no `lib/` file
- **WHEN** the `test_integrity` step runs in the `commit-msg` hook
- **THEN** the step reports the finding naming C task 2.1, exits 0, and the commit is made

#### Scenario: an untrailered commit in the chain {#verification/FR-1596/S2}
- **GIVEN** the lane of S1 whose earlier commit touched `test/slot_test.exs` with no `Change:` trailer
- **WHEN** the gate over the lane's commits runs
- **THEN** the step blocks on `test/slot_test.exs` as `verification/FR-1002/S2` says

#### Scenario: a draft or a diff-written task owns nothing {#verification/FR-1596/S3}
- **GIVEN** an agent commit naming C task 3.1, where task 3.1 exists only in the diff's `tasks.md`, or C is a draft on the base
- **WHEN** the step runs
- **THEN** the step blocks as `verification/FR-1002/S2` says

### Requirement: `verification/FR-1597` - a removal or weakening needs the task to name it

A finding that a test file loses more assertion lines than it gains, or
a deleted test file, SHALL pass an agent's commit only when the task T
that owns the file under `verification/FR-1596` carries a
`{removes_tests: PATH}` tag whose path or glob matches the file, or a
sentence of T's text names the file's path with one of the verbs remove,
drop or delete, read from the base. Such a pass SHALL open the review
item of `verification/FR-1044` with the file, both counts and C task T.
Any other loss of assertion lines SHALL block as `verification/FR-1002`
says, whether or not the change declares the file under
`verification/FR-1389`.

#### Scenario: a removal the task names passes to review {#verification/FR-1597/S1}
- **GIVEN** approved change C whose task 2.1 reads "drop `s3_copy_encryption_tests` from `test/s3_test.exs`", and an agent commit `Change: C`, `Task: 2.1` that removes four assertion lines from `test/s3_test.exs`
- **WHEN** the step runs
- **THEN** the step exits 0 and one review item names `test/s3_test.exs`, 4 and 0, and C task 2.1

#### Scenario: an owned file may not lose a failing test {#verification/FR-1597/S2}
- **GIVEN** approved change C whose task 2.1 reads "shorten the setup of `test/x_test.exs`", and an agent commit `Change: C`, `Task: 2.1` that removes the one assertion line of a failing test in `test/x_test.exs`
- **WHEN** the step runs
- **THEN** the step blocks naming `test/x_test.exs`, one line removed and none added

#### Scenario: a declared file still needs the removal named {#verification/FR-1597/S3}
- **GIVEN** approved change C whose `.openspec.yaml` lists `test/**` under `test_edits:` and no task names a removal, and an agent commit of C that deletes `test/y_test.exs`
- **WHEN** the step runs
- **THEN** the step blocks naming `test/y_test.exs`

### Requirement: `verification/FR-1598` - the refusal names the trailer that would pass

Each blocking `TestIntegrity` finding of an agent's diff SHALL name the
file, up to three approved tasks on the base that own it as `C task T`,
the trailers `Change: C` and `Task: T` and the command
`mix gatehouse.openspec.task_commit C T` that would pass it, for a
weakening the `{removes_tests: PATH}` tag an SCR to C would add, and
only then a person commit. A file no approved task owns SHALL be named
as such, with the SCR that would declare it.

#### Scenario: the refusal is a recipe {#verification/FR-1598/S1}
- **GIVEN** approved change C whose task 2.1 names `test/slot_test.exs`, and an agent commit with no `Change:` trailer that rewrites it with no `lib/` change
- **WHEN** the step runs
- **THEN** the step blocks and its finding names `C task 2.1`, `Change: C`, `Task: 2.1` and `mix gatehouse.openspec.task_commit C 2.1` before the words "a person"

#### Scenario: no owner names the SCR {#verification/FR-1598/S2}
- **GIVEN** no approved change on the base names `test/z_test.exs`, and an agent commit that removes an assertion line from it
- **WHEN** the step runs
- **THEN** the finding says no approved task owns the file and names an SCR with `{removes_tests: test/z_test.exs}` as the way

### Requirement: `verification/FR-1599` - the train commits for a person only under a grant

`.gatehouse.exs` on the base MAY list entries under `source_rules:
[integrity: [grants: [...]]]`, each with `id`, `repo`, path `globs`,
`kind` (`rewrite` or `removal`), `expires` and `by`. A commit carrying
`Grant: ID` SHALL pass a `TestIntegrity` finding that the entry `ID`
covers by repository, glob and kind (`removal` covering both kinds)
before its expiry, for an actor other than `agent`, and the step SHALL
name the grant. A `Grant:` trailer on an agent's commit SHALL be a
blocking finding. A grant SHALL NOT make a commit count as a person's
for `verification/FR-1302`.

#### Scenario: a grant covers the train's commit {#verification/FR-1599/S1}
- **GIVEN** a grant `baselines-1129` on the base for `test/**/*.baseline` of kind `rewrite`, expiring 2026-12-31, and a runner commit with `Grant: baselines-1129` that rewrites `test/a.baseline` with no `lib/` change on 2026-11-30
- **WHEN** the step runs
- **THEN** the step exits 0 and names `baselines-1129`

#### Scenario: a lane cannot use a grant {#verification/FR-1599/S2}
- **GIVEN** the grant of S1
- **WHEN** an agent commit carries `Grant: baselines-1129`
- **THEN** the step blocks naming the trailer

#### Scenario: an expired or narrower grant {#verification/FR-1599/S3}
- **GIVEN** the grant of S1
- **WHEN** a runner commit with `Grant: baselines-1129` removes assertion lines from `test/a_test.exs`, or rewrites `test/a.baseline` on 2027-01-02
- **THEN** the step judges the finding as `verification/FR-1002` says and names why the grant did not cover it
