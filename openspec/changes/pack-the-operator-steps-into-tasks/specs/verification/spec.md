## ADDED Requirements

### Requirement: `verification/FR-1193` - approve reports a no-op and a blocked batch

`mix gatehouse.openspec.approve` SHALL print "already approved, nothing to
commit" and exit 0 when every named change is already approved, and SHALL
NOT print "approved ID" for a change it did not change. When an unarchived
dependency of one change blocks the batch commit, the message SHALL name that
change and that dependency and say the whole batch is held.

#### Scenario: nothing to do is said {#verification/FR-1193/S1}
- **GIVEN** two approved changes
- **WHEN** `approve A B --commit` runs
- **THEN** the output is "already approved, nothing to commit", no commit is made and the exit is 0

#### Scenario: the blocker is named {#verification/FR-1193/S2}
- **GIVEN** changes A and B where B depends on an unarchived change C
- **WHEN** `approve A B --commit` runs
- **THEN** the message names B and C and says A is held with B

### Requirement: `verification/FR-1194` - one command commits a read-only path

`mix gatehouse.openspec.commit_readonly --by person|orchestrator -m MSG
PATH...` SHALL commit the paths with the trailer `Approved-By: BY` and SHALL
refuse, committing nothing, when the paths lie under more than one change
directory.

#### Scenario: the trailer is added {#verification/FR-1194/S1}
- **GIVEN** an edited approved `contract.yaml` of one change
- **WHEN** the command runs with `--by orchestrator`
- **THEN** the commit message ends with `Approved-By: orchestrator`

#### Scenario: two change directories are refused {#verification/FR-1194/S2}
- **GIVEN** edits under two change directories
- **WHEN** the command runs
- **THEN** it exits 1 naming both directories and commits nothing

### Requirement: `verification/FR-1195` - one command makes a lane worktree ready

`mix gatehouse.worktree NAME --from SHA` SHALL create the worktree for
branch `lane/NAME` at SHA beside the repository, run `mix deps.get` in it, run
`npm ci` in `assets` when `assets/package-lock.json` exists, and print the
gate command to run with `MIX_ENV=test`. A failing step SHALL stop it naming
the step.

#### Scenario: a lockfile triggers npm ci {#verification/FR-1195/S1}
- **GIVEN** a repository whose `assets` holds a lockfile
- **WHEN** the command runs
- **THEN** the worktree exists at SHA, both installs ran and the gate command is printed

#### Scenario: no assets skips npm {#verification/FR-1195/S2}
- **GIVEN** a repository with no `assets` lockfile
- **WHEN** the command runs
- **THEN** `npm ci` does not run
