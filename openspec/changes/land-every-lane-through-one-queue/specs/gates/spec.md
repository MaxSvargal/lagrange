## ADDED Requirements

### Requirement: `gates/FR-003` - a push of a tree that passed prepush runs only the fast checks

Every green `mix prepush` SHALL record a `prepush` verdict for the tree
it started on in the verdict record, with the Elixir and OTP versions and
the time. The verdict record SHALL live under the repository's common git
directory, so every worktree reads one record. `mix prepush` SHALL run
only the fast checks (`mix openspec.check` and the commit message checks)
and print `prepush: tree TREE passed at TIME; fast checks only` when the
checkout has no modified, staged or untracked path, the record holds a
green `prepush` verdict for `HEAD^{tree}`, and its Elixir and OTP
versions equal the running ones. Otherwise, or with
`GATEHOUSE_PREPUSH_FULL=1`, it SHALL run in full. `mix gatehouse.verdict
[TREE] [--gate GATE]` SHALL print each verdict the record holds for the
tree, `HEAD^{tree}` by default, and exit 0 when the named gate's latest
verdict is green, 1 when it is red and 2 when there is none.

#### Scenario: the landed tree is pushed {#gates/FR-003/S1}
- **GIVEN** a clean checkout whose head tree holds a green `prepush` verdict recorded from a lane worktree of the same repository, and a step shim recording which steps run
- **WHEN** `mix prepush` runs in the main checkout
- **THEN** it prints the fast-path line, and only the fast checks ran

#### Scenario: an untracked file {#gates/FR-003/S2}
- **GIVEN** the checkout of S1 with an untracked `lib/new.ex`
- **WHEN** `mix prepush` runs
- **THEN** every prepush step runs

#### Scenario: no verdict, or a red one {#gates/FR-003/S3}
- **GIVEN** a clean checkout whose head tree has no `prepush` verdict, and then one whose latest `prepush` verdict is red
- **WHEN** `mix prepush` runs in each
- **THEN** every step runs in both

#### Scenario: another toolchain {#gates/FR-003/S4}
- **GIVEN** the checkout of S1 whose verdict names another OTP version
- **WHEN** `mix prepush` runs
- **THEN** every step runs

#### Scenario: forced {#gates/FR-003/S5}
- **GIVEN** the checkout of S1
- **WHEN** `GATEHOUSE_PREPUSH_FULL=1 mix prepush` runs
- **THEN** every step runs

#### Scenario: the verdict command {#gates/FR-003/S6}
- **GIVEN** a tree with a green `prepush` and a red `handback` verdict
- **WHEN** `mix gatehouse.verdict TREE --gate prepush` runs, then `--gate handback`, then `--gate precommit`
- **THEN** they exit 0, 1 and 2, and each prints the verdicts the record holds for the tree
