## ADDED Requirements

### Requirement: `testing/FR-1639` - a template change selects the tests that render it

Every file under a configured template root (`tests: template_roots:` in
`.gatehouse.exs`) SHALL be a file of the test closure, and a string
literal in a source that names a file relative to the template root of
the source's own package SHALL be an edge from that source to the file, so
that a diff changing a template selects every test whose closure holds a
source that reads it. A literal that names no file under that root SHALL
add no edge.

#### Scenario: a template change selects its reader's tests {#testing/FR-1639/S1}
- **GIVEN** a fixture project with `template_roots: ["packages/*/priv/templates"]`, a package `gen` whose source `Gen.Subscriptions` calls `template("subscriptions/domain.ex")`, a file `packages/gen/priv/templates/subscriptions/domain.ex`, a test in `gen` and a test in another package `pay` that both name `Gen.Subscriptions`, and a third test that names neither
- **WHEN** `mix gatehouse.affected --since BASE --dry-run` runs after a commit that changes only the template
- **THEN** it selects the two tests that reach `Gen.Subscriptions` and not the third

#### Scenario: a literal that names no template adds no edge {#testing/FR-1639/S2}
- **GIVEN** the fixture of S1 where `Gen.Subscriptions` also holds the literal `"plans.ex"`, and no `packages/gen/priv/templates/plans.ex` exists, and `packages/gen/priv/templates/plans.ex.bak` changes
- **WHEN** the closure of the `gen` test is computed
- **THEN** it holds `packages/gen/priv/templates/subscriptions/domain.ex` and no other template file

### Requirement: `testing/FR-1640` - a generator change re-records every golden it renders, and nothing else does

`mix gatehouse.golden.record [--since REF]` SHALL run with
`GOLDEN_RECORD=1`, in every package, each test that calls
`Gatehouse.Tests.Golden.check/3` and that the diff since REF (the merge
base with the base branch by default) selects, and SHALL print each golden
file it wrote. It SHALL refuse, recording nothing, when the diff changes no
file under a template root and no source of a test it would run, naming
each golden. A check on the branch diff SHALL fail naming each `.golden`
file the diff changes whose writing test the diff does not select.

#### Scenario: one template change re-records goldens in two packages {#testing/FR-1640/S1}
- **GIVEN** the fixture of `testing/FR-1639/S1` where the `gen` test and the `pay` test each check a golden file, both stale after a change to `subscriptions/domain.ex`
- **WHEN** `mix gatehouse.golden.record` runs
- **THEN** both golden files equal what their tests render, each path is printed, and the third test did not run

#### Scenario: no generator change, no recording {#testing/FR-1640/S2}
- **GIVEN** the fixture of S1 where the branch changes only a README
- **WHEN** `mix gatehouse.golden.record` runs
- **THEN** it exits non-zero naming the two golden files and that the diff changes no template or generator source, and no golden file changes

#### Scenario: a hand-edited golden fails the check {#testing/FR-1640/S3}
- **GIVEN** the fixture of S1 where the branch adds one line to the `pay` golden file and changes no template or source
- **WHEN** the golden check runs on the branch diff
- **THEN** it fails naming the `pay` golden file and `mix gatehouse.golden.record`
