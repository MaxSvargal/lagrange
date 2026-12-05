## ADDED Requirements

### Requirement: `gates/FR-1586` - a static finding the base already has does not refuse a commit

When the commit gate of `testing/FR-1344` finds a static step (`source_rules`, `dsl_rules`, `package_surface`,
`dead_paths`) red, it SHALL check each of the step's findings located in a file the staged tree's diff from its merge
base with the base does not touch against the same step on the merge base's tree, read from the step's key on that tree
or run there once. A finding the base has too, by step, file and message, SHALL be reported as a base finding: one
`base finding: STEP FILE[:LINE] MESSAGE` line, a `base-finding` note in the lane report, and the step's row marked
`base`. When every finding of every red step is a base finding, the commit SHALL be made and its verdict recorded as
warned. A finding the base does not have, a finding in a file the diff touches and a finding with no file SHALL refuse
the commit as before. When the merge base cannot be graded, every finding SHALL stay the commit's own.

#### Scenario: a base red in an untouched file lets the commit pass {#gates/FR-1586/S1}
- **GIVEN** a fixture checkout whose base has a `source_rules` finding in `lib/old.ex`, and a staged diff touching only `lib/new.ex`
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** the commit is made, the output holds `base finding: source_rules lib/old.ex`, and the record holds a warned verdict on the staged tree

#### Scenario: a new finding in an untouched file still refuses {#gates/FR-1586/S2}
- **GIVEN** a fixture checkout whose base is green, and a staged diff in `lib/new.ex` that makes `package_surface` report `lib/old.ex`
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** no commit is made and the output names `package_surface` and `lib/old.ex` as the commit's own finding

#### Scenario: a base finding in a touched file still refuses {#gates/FR-1586/S3}
- **GIVEN** the base of S1 and a staged diff that edits `lib/old.ex` and keeps its finding
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** no commit is made and the finding in `lib/old.ex` is named as the commit's own

#### Scenario: a base that cannot be graded keeps the findings the commit's {#gates/FR-1586/S4}
- **GIVEN** the checkout of S1 with the merge base's tree unreadable for the step
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** no commit is made and the output says the base could not be graded
