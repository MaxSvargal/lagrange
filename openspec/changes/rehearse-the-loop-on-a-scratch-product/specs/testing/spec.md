## ADDED Requirements

### Requirement: `testing/FR-12192` - the rehearsal runs a seeded scratch product through a scripted agent CLI

The stand SHALL generate a scratch product from a seed: a number of
approved changes (default 8) of a number of tasks (default 3), each task
a module and its test, and per change a script of actions keyed by task
and turn. The same seed SHALL give the same bytes. The stand SHALL
provide `rh-claude`, an agent CLI that the real `Lagrange.Loop.Agent.Cli`
runs as its executable. It SHALL key each turn by the change, the task
list and the role the prompt names, never by a global counter, so
parallel slots share one install. Per task and turn it SHALL play the
scripted action, `edit` by default: `edit` writes the task's files,
`fail` writes them broken, `commit` writes and commits them, `hang S`
writes nothing for S seconds, `ask TEXT` ends the turn blocked on TEXT,
`exit N TEXT` prints TEXT and exits N. It SHALL answer a reviewer `pass`.
Before anything else, each turn SHALL write its working directory and its
whole environment to a probe file named by run, key and turn, outside
the worktree. The stand's world SHALL run its coder and reviewer through
`Agent.Cli` with such an executable when asked.

#### Scenario: one seed, one product {#testing/FR-12192/S1}
- **GIVEN** seeds 7 and 8
- **WHEN** the product is generated twice from seed 7 and once from seed 8
- **THEN** both products of seed 7 are equal, seed 8's differs, and seed 7's has 8 changes of 3 tasks with two `fail` and one `commit` action

#### Scenario: parallel slots play each task's script and probe each turn {#testing/FR-12192/S2}
- **GIVEN** one `rh-claude` install, two slots of a two-change product, one change scripted `fail`, `edit`, `ask`, `exit 1`, `hang 30`, the other `commit`
- **WHEN** `Agent.Cli` runs the first turn of each change at once, then the first change's later turns and a reviewer turn
- **THEN** the first change's module is broken, then whole; the second's is committed; the turns end blocked, exited 1 and silent; the reviewer passes; and each of the 7 turns left a probe with its working directory and the request's environment

#### Scenario: a world lands 8 changes to one tree per seed {#testing/FR-12192/S3}
- **GIVEN** the 8-change product of seed 11 in two worlds whose coder is `rh-claude` through `Agent.Cli`
- **WHEN** each world steps until every task's files are on its mirror's main
- **THEN** every loop converged, both mains hold the same tree, every change left a coder probe, and no probe holds `MIX_BUILD_ROOT`
