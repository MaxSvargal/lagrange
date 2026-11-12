## ADDED Requirements

### Requirement: `testing/FR-1212` - a gate names a missing setup step first

Before its first step, a `precommit` or `prepush` run SHALL check that the
checkout's `deps` holds every dependency of `mix.lock` and, when
`assets/package-lock.json` exists, that `assets/node_modules` exists. A gap
SHALL end the run with status `environment`, naming each missing item and
`mix gatehouse.lane.setup`, and no step SHALL run.

#### Scenario: no deps {#testing/FR-1212/S1}
- **GIVEN** a worktree made with `git worktree add` and no `deps`
- **WHEN** `mix precommit` runs
- **THEN** it ends `environment` naming `deps` and `mix gatehouse.lane.setup`, with no step run

#### Scenario: no asset modules {#testing/FR-1212/S2}
- **GIVEN** a tree with `deps` and an `assets/package-lock.json` but no `assets/node_modules`
- **WHEN** `mix precommit` runs
- **THEN** it ends `environment` naming `assets/node_modules`

### Requirement: `testing/FR-1213` - one command prepares an existing tree

`mix gatehouse.lane.setup` SHALL run in the current worktree `mix deps.get`, then
the asset preparation of `testing/FR-1184`, and SHALL change nothing in a tree that is already
prepared.

#### Scenario: a bare tree is prepared {#testing/FR-1213/S1}
- **GIVEN** a worktree with no `deps` and no `assets/node_modules`
- **WHEN** `mix gatehouse.lane.setup` runs
- **THEN** both exist and `mix precommit` passes its first check

#### Scenario: a prepared tree is left alone {#testing/FR-1213/S2}
- **GIVEN** a prepared worktree
- **WHEN** `mix gatehouse.lane.setup` runs twice
- **THEN** no file under `deps` or `assets/node_modules` changes
