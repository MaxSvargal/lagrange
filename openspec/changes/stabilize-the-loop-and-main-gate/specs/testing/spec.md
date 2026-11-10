## MODIFIED Requirements

### Requirement: `testing/FR-009` — package tests give the same outcome every run

A framework package's tests SHALL NOT sleep. Time SHALL come from a clock
the test controls, and a wait SHALL be a message or a bounded poll. A test
that is not `async: true` SHALL state why on the line above its `use`. A
package's count of synchronous tests SHALL have a ceiling that only goes
down. A repeat check SHALL run a package's suite several times with random
seeds and report every test whose outcome differed between runs. It SHALL
run in a lane's hand-back (`mix gatehouse.handback`) for each package whose
test files the lane adds or changes, and SHALL NOT run in `mix prepush`.

#### Scenario: a sleeping test is refused {#testing/FR-009/S1}
- **WHEN** a package test calls `Process.sleep` or `:timer.sleep`
- **THEN** the determinism check fails, naming the file and line

#### Scenario: an unexplained synchronous test is refused {#testing/FR-009/S2}
- **WHEN** a package test file uses `async: false` with no `# Sync:` reason above its `use`
- **THEN** the determinism check fails, naming the file

#### Scenario: a test whose outcome depends on the seed is reported {#testing/FR-009/S3}
- **WHEN** the repeat check runs a suite holding a test that passes or fails by the seed's order
- **THEN** it reports that test, with a seed that fails it

#### Scenario: the repeat check runs at hand-back, not in prepush {#testing/FR-009/S4}
- **GIVEN** a lane that changed one test file of `gatehouse` and nothing in `lagrange_loop`
- **WHEN** `mix gatehouse.handback` runs, and `mix prepush` runs on the same tree
- **THEN** the hand-back runs the repeat check over `gatehouse` only, and the prepush runs no repeat check

## ADDED Requirements

### Requirement: `testing/FR-1190` - the hooks come from gatehouse, and a push to main reads the landing's prepush record

The repository's git hooks SHALL be the ones under `packages/gatehouse/priv/githooks`, named by `core.hooksPath`, and the repository SHALL keep no other hook directory. The `pre-push` hook SHALL, for a push that updates `refs/heads/main` or `refs/heads/master` to a commit, run `mix gatehouse.passed prepush <sha>`, which reads the pass `mix prepush` recorded on that tree (`coding-loop/FR-249`) and runs no suite. For a push that updates or deletes any other ref under `refs/heads/` or `refs/tags/` it SHALL run `mix openspec.check`, and for a push of only other refs it SHALL run nothing and exit 0. Its exit status SHALL be that of the first command that fails.

#### Scenario: a landed push to main reads the record {#testing/FR-1190/S1}
- **GIVEN** a repository whose head has a recorded prepush pass
- **WHEN** the hook receives a push of that head to `refs/heads/main`
- **THEN** `mix gatehouse.passed prepush` runs, no `mix prepush` or `mix precommit` runs, and the hook exits 0

#### Scenario: a failed check refuses the push {#testing/FR-1190/S2}
- **GIVEN** `mix openspec.check` exits 1, and a head with no recorded prepush pass
- **WHEN** the hook receives a push to another branch, and a push of that head to `refs/heads/main`
- **THEN** the hook exits 1 both times

#### Scenario: one hook source {#testing/FR-1190/S3}
- **GIVEN** the repository after `mix lagrange.setup` or a fresh clone's install
- **WHEN** `git config core.hooksPath` is read and the tree is listed
- **THEN** it names `packages/gatehouse/priv/githooks`, which holds `commit-msg`, `pre-commit` and `pre-push`, and no `.githooks/` directory exists

#### Scenario: a push of only claim refs runs no check {#testing/FR-1190/S4}
- **GIVEN** `mix openspec.check` would exit 1
- **WHEN** the hook receives a push of only `refs/ids/testing/FR-1` or `refs/claims/x`
- **THEN** no `mix` command runs and the hook exits 0, while a push of a tag in the same repository runs `mix openspec.check`

### Requirement: `testing/FR-1188` - container and role converge tests run in tiers and at night, never in prepush

`:integration_docker` tests SHALL NOT run from a plain `mix test` in `lagrange_host`, `ops` or `lagrange_browser`, from `mix test.affected` with or without `--gate`, nor from `mix prepush`. They SHALL run when named by `--only` or `--include`, from `mix test.tiers`, and in the nightly whole proof of the loop host (`deployment/FR-295`). A machine with no Docker daemon SHALL print that the tier did not run.

A test module that converges a role through `LagrangeHost.LocalPlay` SHALL carry the tag `:local_play`, and a test module of `lagrange_host` that calls `LocalPlay` without it SHALL fail the suite naming the file. `:local_play` tests SHALL NOT run from a plain `mix test`, from `mix test.affected` with or without `--gate`, nor from `mix prepush`. `mix test.tiers` SHALL run them when the diff it is given changes a path under `packages/lagrange_host/priv/`, and the nightly whole proof of the loop host (`deployment/FR-295`) SHALL run them. They SHALL run on a container or a scratch directory, never on the converged host (`deployment/FR-304`).

#### Scenario: prepush holds role converges back {#testing/FR-1188/S1}
- **GIVEN** a diff that changes `packages/lagrange_host/lib/lagrange_host/molecule.ex` only
- **WHEN** the lanes are built for `mix test.affected --gate`, and for `mix test.tiers`
- **THEN** no lane holds a `:local_play` module, and `mix test.tiers` runs none

#### Scenario: a role change runs the host lane {#testing/FR-1188/S2}
- **GIVEN** a diff that changes `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml`
- **WHEN** `mix test.tiers` runs
- **THEN** it runs a `lagrange_host` lane with `--only local_play`

#### Scenario: an untagged converge test fails the suite {#testing/FR-1188/S3}
- **WHEN** a `lagrange_host` test module calls `LagrangeHost.LocalPlay.run` without `@moduletag :local_play`
- **THEN** the suite fails naming the file

#### Scenario: a plain run starts no container {#testing/FR-1188/S4}
- **WHEN** `mix test` runs a Molecule test file in `lagrange_host` with a `docker` on the path that records each call
- **THEN** the test is excluded and `docker` is never called

#### Scenario: the gate holds the Docker tier back {#testing/FR-1188/S5}
- **WHEN** the lanes are built for `mix test.affected`, for `--gate` and for `mix test.tiers`
- **THEN** the first two exclude `integration_docker`, leave out a file whose module carries it and add no lane with `--only integration_docker`, and `mix test.tiers` adds one per package

#### Scenario: no daemon, no lane {#testing/FR-1188/S6}
- **WHEN** the tier's probe answers false and `mix test.tiers` runs
- **THEN** it adds no Docker lane and prints that the tier did not run

### Requirement: `testing/FR-1189` - the loop's topology is tested under injected faults

A test suite SHALL run the watch, its loops, the landing and the loop host's green proof against a bare mirror and loop clones in a scratch directory, with stub coder, gate and `systemd-run` commands, and SHALL inject each of these faults: the watch killed during a coder turn; a red base; a clone whose local branch diverged from the mirror; a gate that never answers; a deploy, meaning a fast-forward of the clone and a watch restart, during a turn; and an `origin` fetched before the mirror moved. After every watch tick it SHALL check the invariants: the mirror's `green` is `main` or an ancestor of it; every live loop's branch was cut from `green` or an ancestor of it; no clone holds a local commit on `main`; and every approved change with no live loop has a finished loop or is startable. A container variant of the suite SHALL run in the nightly whole proof.

#### Scenario: the invariants hold under each fault {#testing/FR-1189/S1}
- **WHEN** the suite runs each fault for at least five ticks
- **THEN** every invariant holds after every tick, and no loop ends `orphaned`

#### Scenario: an invariant broken on purpose is caught {#testing/FR-1189/S2}
- **GIVEN** a stub landing that pushes `main` without `green`
- **WHEN** the suite runs one tick
- **THEN** it fails naming the invariant, the tick and both shas

#### Scenario: a red base and a stale origin {#testing/FR-1189/S3}
- **GIVEN** a mirror whose `main` is red and ahead of `green`, and a clone whose `origin` refs predate the mirror's last push
- **WHEN** the watch ticks
- **THEN** each startable change starts from `green`, none is refused over the base, and the landing that follows proves its merged tree before `main` and `green` move together

## REMOVED Requirements

### Requirement: `testing/FR-936` — container tests run when asked and in the push gate's tier

**Reason**: `mix prepush` no longer runs `integration_docker`; the tier
runs from `mix test.tiers` and the nightly whole proof. Docker and Molecule
steps were among the 1197 s to 8247 s steps of the red proofs to
2026-11-10.

**Migration**: Its rule and scenarios move to `testing/FR-1188` (S4 to
S6), without the gate lane. The archive commit moves the
`testing/FR-936/S1` to `S3` rows of `openspec/specs/obligations.lock` and
the test tags that cite them to `testing/FR-1188/S4` to `S6`.

### Requirement: `testing/FR-1112` - a push to main runs the process check, then precommit, and reads no prepush record

**Reason**: `.githooks/` is deleted for one hook source,
`packages/gatehouse/priv/githooks`, and a landing records the `prepush`
pass of the exact tree it pushes (`coding-loop/FR-249`), so a push to
`main` reads that record instead of running `precommit`.

**Migration**: `testing/FR-1190` holds the hook's rule. `ops/test/pre_push_hook_test.exs`
and `ops/test/pre_push_claim_refs_test.exs` run against the gatehouse
hook; the archive commit moves the `testing/FR-1112/S1` to `S4` rows of
`openspec/specs/obligations.lock` to `testing/FR-1190`.
