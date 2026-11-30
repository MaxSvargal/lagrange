## ADDED Requirements

### Requirement: `verification/FR-9109` - a test is suspect when its scenario changed after it

A test linked to a scenario SHALL be suspect for that scenario when the
scenario's digest in `openspec/specs/obligations.lock` differs from every
digest the scenario had in the tree of the commit that last changed the
test, counting both the living spec and every open change's spec delta of
that tree. A test SHALL be linked by the links it already declares: a
scenario or subject key (`testing/FR-016`), and a `# protects:` or
`# guards:` line naming the scenario or its requirement. `mix
gatehouse.openspec.suspects [--since REF]` SHALL print one line per
suspect, `<scenario> <test> moved in <commit>`, for the scenarios whose
lock rows the diff since REF changed, or for every scenario without
`--since`.

#### Scenario: a test older than its scenario's new text is suspect {#verification/FR-9109/S1}
- **GIVEN** a fixture repository whose test `a_test.exs` carries `@tag scenario: "fixture/FR-300/S1"`, and a later commit that changes the THEN clause of `fixture/FR-300/S1` in the living spec and its lock row, touching no test
- **WHEN** `mix gatehouse.openspec.suspects` runs
- **THEN** it prints `fixture/FR-300/S1 test/a_test.exs moved in` that commit

#### Scenario: a test written against the change's delta is not suspect {#verification/FR-9109/S2}
- **GIVEN** the fixture of S1 where an open change's delta held the new text of `fixture/FR-300/S1` when `a_test.exs` last changed, and a later archive commit moved the delta into the living spec and its lock row
- **WHEN** `mix gatehouse.openspec.suspects` runs
- **THEN** it prints no line for `fixture/FR-300/S1`

#### Scenario: a protects line links the whole requirement {#verification/FR-9109/S3}
- **GIVEN** the fixture of S1 where a second test `b_test.exs` has no tag and the line `# protects: fixture/FR-300 - the rule`, last changed before the move
- **WHEN** `mix gatehouse.openspec.suspects` runs
- **THEN** it prints a line for `b_test.exs` as well as for `a_test.exs`

### Requirement: `verification/FR-9110` - a diff that moves a scenario re-confirms its tests

The check on a branch diff SHALL fail naming each test the diff makes
suspect (`verification/FR-9109`) for a scenario whose lock row the diff
changed, unless the diff also changes that test or the confirmations file
(`confirmed:` in the OpenSpec settings, default `openspec/confirmed.tsv`)
holds a row `<scenario>\t<digest>\t<reason>` with the scenario's current
digest and a non-empty reason. `mix gatehouse.openspec.confirm SCENARIO
REASON` SHALL write that row with the current digest, replacing an older
row of the same scenario. A row whose digest is not the scenario's current
one SHALL count as absent and SHALL be named as stale.

#### Scenario: a moved scenario with an untouched test fails {#verification/FR-9110/S1}
- **GIVEN** the fixture of `verification/FR-9109/S1` as a branch whose diff holds the spec and lock change
- **WHEN** the check runs on the branch diff
- **THEN** it fails naming `fixture/FR-300/S1`, `test/a_test.exs`, a change to the test and `mix gatehouse.openspec.confirm`

#### Scenario: a confirmation clears the suspect {#verification/FR-9110/S2}
- **GIVEN** the branch of S1 after `mix gatehouse.openspec.confirm fixture/FR-300/S1 "the test asserts the clause by name"` and its commit
- **WHEN** the check runs on the branch diff
- **THEN** it passes, and the confirmations file holds one row for `fixture/FR-300/S1` with the lock's current digest

#### Scenario: a confirmation of an older text is stale {#verification/FR-9110/S3}
- **GIVEN** the branch of S2 and a further commit that changes the scenario's THEN clause and its lock row again
- **WHEN** the check runs on the branch diff
- **THEN** it fails naming `test/a_test.exs` and the confirmation row of `fixture/FR-300/S1` as stale
