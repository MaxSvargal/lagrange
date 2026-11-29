## ADDED Requirements

### Requirement: `testing/FR-1461` - one list of preparation steps for every checkout

`mix gatehouse.prepare [DIR]` SHALL run `mix compile` under
`MIX_ENV=test` in `DIR` (default: the project root), then each of the
product's preparation commands in order. A section module of
`.gatehouse.exs` that exports `prepare/1` SHALL supply those commands.
When none does, the commands SHALL be the ones the product's shape calls
for: `assets.build` when the root has an `assets/` directory and an
`assets.build` alias, else `cmd --app APP mix assets.build` for each
umbrella app under `apps/` that has both. A command that fails SHALL be
named with the end of its output, the rest SHALL still run, and the task
SHALL exit 1 at the end. `Lagrange.Loop.Worktree.prepare/2` and the
session-start hook SHALL take their steps after `compile` from the same
list.

#### Scenario: an umbrella's shape gives its steps {#testing/FR-1461/S1}
- **GIVEN** a fixture umbrella with `apps/web/assets/` and an `assets.build` alias in `apps/web/mix.exs`, `apps/core` with neither, and no `prepare:` declared
- **WHEN** `mix gatehouse.prepare` runs
- **THEN** it ran `compile` and then `cmd --app web mix assets.build`, and nothing for `core`

#### Scenario: a declared list wins {#testing/FR-1461/S2}
- **GIVEN** the same fixture with `loop: [prepare: []]` declared through `Lagrange.Loop.Config`
- **WHEN** `mix gatehouse.prepare` runs
- **THEN** it ran `compile` and nothing after it

#### Scenario: a failed step is named and the rest run {#testing/FR-1461/S3}
- **GIVEN** two declared steps, the first exiting 1
- **WHEN** `mix gatehouse.prepare` runs
- **THEN** the output names the first step with its output, the second step ran, and the task exits 1

#### Scenario: the loop slot runs the same steps {#testing/FR-1461/S4}
- **GIVEN** the fixture of S1 as a loop repository
- **WHEN** `Lagrange.Loop.Worktree.prepare/2` prepares a cold worktree of it
- **THEN** its recorded steps after `compile` equal `Gatehouse.Prepare.steps/1` of the fixture

### Requirement: `testing/FR-1462` - the worktree check names a worktree's missing setup

`mix gatehouse.worktree.check [DIR]` SHALL also name each of these, with
the one command that fixes it:

- a tracked `package-lock.json` with no `node_modules` beside it;
- a `_build` that is a symbolic link;
- a `.env` the repository's main checkout has and `DIR` lacks;
- a `_build/*/lib/NAME` directory where `NAME` is neither a dependency in
  `mix.lock` nor a project of the repository.

These findings SHALL make the task exit 1 as its other findings do. The
session-start hook SHALL run the check after its preparation and pass its
findings to the session as context without failing the session.

#### Scenario: an umbrella app's node_modules is missing {#testing/FR-1462/S1}
- **GIVEN** a worktree with `apps/web/assets/package-lock.json` and no `apps/web/assets/node_modules`
- **WHEN** `mix gatehouse.worktree.check` runs
- **THEN** it exits 1, naming `apps/web/assets` and `npm ci --prefix apps/web/assets`

#### Scenario: a linked build and a missing .env {#testing/FR-1462/S2}
- **GIVEN** a worktree whose `_build` links to the main checkout's, and a main checkout holding `.env` the worktree lacks
- **WHEN** the check runs
- **THEN** it names both, with a copy-on-write clone of `_build` and a copy of `.env` as the fixes

#### Scenario: a stale build directory {#testing/FR-1462/S3}
- **GIVEN** `_build/test/lib/old_app` and no dependency or project named `old_app`
- **WHEN** the check runs
- **THEN** it names `_build/test/lib/old_app` with `rm -rf` as the fix

#### Scenario: a set-up worktree passes {#testing/FR-1462/S4}
- **GIVEN** a worktree with every lockfile's `node_modules`, its own `_build`, the main checkout's `.env` and no stale build directory
- **WHEN** the check runs
- **THEN** it exits 0
