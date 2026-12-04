## ADDED Requirements

### Requirement: `verification/FR-1046` - a proposed contract is checked on the commit that changes it

When `openspec: [proposed_contract:]` names a path, the `Gatehouse.OpenSpec`
extension SHALL add a `proposed_contract` step to the `precommit` gate,
scoped to the diff: it SHALL run the check of `verification/FR-1033` on
each open change whose proposed contract, `specs/` or `tasks.md` the
diff changes, and on no other change. The check SHALL also refuse an
entry whose `app:` is neither an app of the project nor named in
backticks by a task line of its change, and an entry whose `test:` path
does not start with `test/` or does not end in `_test.exs`, each finding
naming the change, the file and the entry.

#### Scenario: a wrong proposed contract fails the commit {#verification/FR-1046/S1}
- **GIVEN** `proposed_contract: "proposed/contract.yaml"` and a draft whose proposed contract lists `coding-loop/FR-099/S1`, which its specs do not hold
- **WHEN** a commit changes that draft's proposed contract and `mix gatehouse.run precommit` runs
- **THEN** the `proposed_contract` step fails naming the change, `proposed/contract.yaml` and `coding-loop/FR-099/S1`

#### Scenario: an untouched change is not read {#verification/FR-1046/S2}
- **GIVEN** the draft of S1 unchanged by the diff, and a diff that changes only another draft whose proposed contract is valid
- **WHEN** `precommit` runs
- **THEN** the `proposed_contract` step passes and names one change read

#### Scenario: an app nobody creates {#verification/FR-1046/S3}
- **GIVEN** a draft whose proposed contract maps a scenario to `app: lagrange_nowhere`, which is no project app and which no task line of the draft names, and a second entry for `app: lagrange_new`, which task 2.1 names as "Create `packages/lagrange_new`"
- **WHEN** the check runs
- **THEN** it fails naming `lagrange_nowhere`, and names nothing for `lagrange_new`

### Requirement: `verification/FR-1047` - every reader of a contract parses it

Each reader of a change's `contract.yaml` or proposed contract in
gatehouse, gatehouse_openspec and the coding loop SHALL read it through
`Gatehouse.OpenSpec.Contract.parse/1`, and SHALL NOT match its lines
with a regular expression.

#### Scenario: a contract in flow style {#verification/FR-1047/S1}
- **GIVEN** an archived change whose `contract.yaml` lists `- {id: billing/FR-001/S1, "test": contract/billing/charge_test.exs, app: lagrange_billing}`
- **WHEN** the archived scenarios check runs
- **THEN** it reads `contract/billing/charge_test.exs` as that change's contract test, as it does for the block-style entry

### Requirement: `verification/FR-1048` - the package-test checks run on every commit

The `package_tests` step of `precommit` SHALL run every check
`Ops.PackageTests.checks/0` names, the builder vocabulary and the app
references included, over the packages the diff changes, with the
findings and the `reported:` rule of the step as they are.

#### Scenario: a builder word in a package test {#verification/FR-1048/S1}
- **GIVEN** a diff that adds a test to `packages/lagrange_engine` holding a word the `:vocabulary` check refuses
- **WHEN** `mix gatehouse.run precommit` runs
- **THEN** the `package_tests` step reports a finding naming the file and `vocabulary`, under the step's `reported:` rule

#### Scenario: no check is left to the suite {#verification/FR-1048/S2}
- **WHEN** the step runs over a fixture package that breaks each check of `Ops.PackageTests.checks/0` once
- **THEN** its findings name every one of those checks

### Requirement: `verification/FR-1049` - each reason an orchestrator's approval leaves to the person reads as one clause

Each reason `Gatehouse.OpenSpec.Escalation` gives SHALL read as a clause
that follows "it": "edits the principles (PATHS)", "edits the OpenSpec
settings", "is `blast_radius: critical`", "names in its proposed
contract the resource MODULE, which its proposal does not" and "names in
its proposed contract the app APP, which its proposal does not".

#### Scenario: a widened contract's reason {#verification/FR-1049/S1}
- **GIVEN** a `contained` draft whose proposed contract names `app: lagrange_x`, which its proposal does not
- **WHEN** the orchestrator runs the approve command for it with `--by orchestrator`
- **THEN** the refusal reads "the person's to decide: it names in its proposed contract the app lagrange_x, which its proposal does not", and holds no "it its"

### Requirement: `verification/FR-1172` - precommit scopes its steps by what the work changed since it left the base

`precommit` SHALL decide which `paths:` and `scope:` steps run from the
paths that differ from the commit where HEAD left the base of
`verification/FR-1003`: the work's commits, the working tree and every
untracked file git does not ignore. A clean working tree on a branch
that holds commits the base lacks SHALL NOT make those steps unaffected.

#### Scenario: a committed change on a clean tree {#verification/FR-1172/S1}
- **GIVEN** a branch cut from `main` whose commit changes `lib/a.ex`, and a clean working tree
- **WHEN** `precommit` runs a step whose `paths:` is `lib/**`
- **THEN** the step runs and does not report itself unaffected

#### Scenario: what the base gained is not the work's {#verification/FR-1172/S2}
- **GIVEN** the branch of S1, and `main` gaining `docs/a.md` after the branch was cut
- **WHEN** `precommit` runs a step whose `paths:` is `docs/**`
- **THEN** the step reports itself unaffected by the diff

### Requirement: `verification/FR-1173` - precommit loads the test files of each package the diff changes

The `boundary.packages` step of `precommit` SHALL run on each package
whose `lib/`, `test/` or `mix.exs` the diff changes, and SHALL load that
package's test files with `mix test --warnings-as-errors --dry-run`,
which compiles them and runs no test. A warning in a test file SHALL
fail the step naming the package and the warning, whether or not a test
lane would run that file. Run whole, as `prepush` runs it, the step
SHALL load no test file, since the test lanes compile them.

#### Scenario: a warning in a test file nobody runs {#verification/FR-1173/S1}
- **GIVEN** a package whose test file holds `~S|a\|b|`, which Elixir 1.20 warns about
- **WHEN** the step loads that package's test files
- **THEN** it fails naming the package and the warning, and runs no test

#### Scenario: a diff that changes only a test {#verification/FR-1173/S2}
- **WHEN** the diff changes only `packages/lagrange_host/test/a_test.exs`
- **THEN** `boundary.packages` runs on `packages/lagrange_host`

### Requirement: `verification/FR-1174` - a test lane's `sh` is dash where dash exists

When `dash` is at `/bin/dash` or on the `PATH`, every test lane the
gates start SHALL find `sh` as dash, first on its `PATH`, so a test that
runs `sh` meets the `/bin/sh` of a Debian or Ubuntu host on a macOS
checkout too. Where no dash exists the lane's `PATH` SHALL be unchanged.

#### Scenario: a bash-only script under the lane's sh {#verification/FR-1174/S1}
- **GIVEN** a machine with dash
- **WHEN** a test lane's environment runs `sh -c 'echo ${BASH_VERSION:-dash}'`
- **THEN** it prints `dash`

## REMOVED Requirements

### Requirement: `verification/FR-061` — a smoke journey is a declaration

**Reason**: It grades smoke files under `apps/axonn_web`, a product that
left this repository; nothing in Lagrange can satisfy it, and its
scenario names `PhoenixTest.Playwright`, which Lagrange does not load,
so `Gatehouse.OpenSpec.SpecRefs` reports it on `main`.

**Migration**: Axonn's owner restates it in Axonn's own verification
spec if Axonn keeps smoke journeys. The archive commit drops
`verification/FR-061/S1` and `S2` from
`ops/baselines/unlinked_scenarios.baseline` and rewrites
`openspec/specs/obligations.lock`.
