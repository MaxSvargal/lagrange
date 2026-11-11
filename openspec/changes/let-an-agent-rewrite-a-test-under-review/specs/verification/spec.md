## ADDED Requirements

### Requirement: `verification/FR-1044` - a declared test rewrite passes the commit and waits for a review

A commit message MAY carry `Test-Rewrite: PATH - REASON` trailers, one
per test file. For a test file a trailer names, the
`Gatehouse.SourceRules.TestIntegrity` rule SHALL report its findings and
end `warned` for an agent actor too, instead of refusing, and SHALL
record each finding as an open review item in the verdict record of
`testing/FR-1033`, holding the commit, the file, both assertion counts
and the reason. A trailer that names a path the diff does not change, or
whose reason is empty, SHALL be a finding that blocks, naming the
trailer. A test file the diff changes that no trailer names SHALL be
judged as `verification/FR-1002` says; an assertion line it moves
unchanged to another test file of the diff is no finding there
(`verification/FR-1002/S9`) and needs no trailer.

`mix gatehouse.rewrite` SHALL list the open items, and `mix
gatehouse.rewrite decide COMMIT PATH keep --evidence TEXT` or `decide
COMMIT PATH restore --reason TEXT` SHALL record a verdict naming the
actor. `decide` SHALL refuse `GATEHOUSE_ACTOR=agent`, and `keep` SHALL
refuse an empty `--evidence`. `keep` SHALL close the item. `restore`
SHALL leave it open until a later commit's diff against the base no
longer loses that file's assertions, when it SHALL close by itself.
`mix gatehouse.handback` and the coding loop's finish SHALL refuse while
an item of the branch is open, naming each item.

#### Scenario: a declared rewrite passes {#verification/FR-1044/S1}
- **GIVEN** `GATEHOUSE_ACTOR=agent` and a diff that changes `test/a_test.exs`, removing three `assert` lines and adding one, with no `lib/` change
- **WHEN** the commit carries `Test-Rewrite: test/a_test.exs - flaky test rewritten at its cause`
- **THEN** the step ends `warned` naming the file, 3 and 1, the commit is made, and `mix gatehouse.rewrite` lists one open item with the commit, the file, both counts and the reason

#### Scenario: an undeclared rewrite still blocks {#verification/FR-1044/S2}
- **GIVEN** the diff of S1
- **WHEN** the commit carries no `Test-Rewrite:` trailer
- **THEN** the step blocks naming the file, as `verification/FR-1002/S1` and `S2` say, and no item is recorded

#### Scenario: a trailer that declares nothing {#verification/FR-1044/S3}
- **GIVEN** the diff of S1
- **WHEN** the commit carries `Test-Rewrite: test/b_test.exs - cleanup` and `Test-Rewrite: test/a_test.exs -`
- **THEN** the step blocks naming both trailers

#### Scenario: the hand-back waits for a verdict {#verification/FR-1044/S4}
- **GIVEN** a branch holding the item of S1
- **WHEN** `mix gatehouse.handback` runs, then the orchestrator runs `mix gatehouse.rewrite decide COMMIT test/a_test.exs keep --evidence "verification/FR-1002/S1 still caught"`, then the hand-back runs again
- **THEN** the first hand-back refuses naming the item, and the second passes it

#### Scenario: an agent cannot decide {#verification/FR-1044/S5}
- **GIVEN** the item of S1
- **WHEN** `mix gatehouse.rewrite decide COMMIT test/a_test.exs keep --evidence x` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** it is refused, and the item stays open

#### Scenario: a restore closes on its fix {#verification/FR-1044/S6}
- **GIVEN** the item of S1 decided `restore --reason "the rewrite drops the tenant check"`
- **WHEN** a later commit on the branch restores the three assertions
- **THEN** `mix gatehouse.rewrite` lists no open item, and the verdict record holds the `restore` verdict and the closing commit

### Requirement: `verification/FR-1045` - Lagrange's gate config guards its read-only paths and its tick evidence

Lagrange's `.gatehouse.exs` SHALL list under `readonly:` `.gatehouse.exs`,
`.githooks/**`, `packages/gatehouse_openspec/priv/openspec/principles.md`,
`openspec/specs/**`, `openspec/config.yaml` and
`openspec/changes/*/contract.yaml`, and SHALL set `tick_requires:
["Fault-injection:", "Caught-by:"]`. `Gatehouse.OpenSpec.TaskLedger`
SHALL apply `tick_requires:` only to a task whose text names a scenario
id (`capability/FR-N/Sn`); a task that names none SHALL tick without
those lines.

#### Scenario: an agent edits a living spec {#verification/FR-1045/S1}
- **GIVEN** Lagrange's `.gatehouse.exs`
- **WHEN** `mix gatehouse.run precommit` runs with `GATEHOUSE_ACTOR=agent` on a diff that changes `openspec/specs/verification/spec.md`
- **THEN** the `readonly` step blocks naming that file, and a diff that changes only a change's `proposed/contract.yaml` passes it

#### Scenario: tick evidence where there is behaviour {#verification/FR-1045/S2}
- **GIVEN** a change whose task 1.1 names `verification/FR-1044/S1` and whose task 2.1 reads "Run `mix precommit`"
- **WHEN** an agent's diff ticks both with no `Fault-injection:` or `Caught-by:` line
- **THEN** the check blocks naming task 1.1 and its two missing lines, and names nothing for task 2.1
