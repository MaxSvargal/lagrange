## ADDED Requirements

### Requirement: `coding-loop/FR-362` - an ask is announced when it is raised

A run that parks with an ask SHALL append an `ask` row to the host verdict
stream within the same second, naming the repository, change, task, run,
addressee and the ask's shape, and an answered or withdrawn ask SHALL append
a `closed` row naming the same run. A row SHALL carry no ask text beyond its
first 200 characters.

#### Scenario: an overflow ask {#coding-loop/FR-362/S1}
- **GIVEN** a run of change X whose task 2.1 parks with an overflow ask
- **WHEN** the run parks
- **THEN** the stream holds an `ask` row for X, task 2.1 and the run, addressed to the orchestrator

#### Scenario: an answer closes it {#coding-loop/FR-362/S2}
- **GIVEN** an open `ask` row for run R
- **WHEN** R is answered
- **THEN** the stream holds a `closed` row for R, and the idle alarm no longer counts it

### Requirement: `coding-loop/FR-363` - a parked task is not run again

A run of a change SHALL not start a session on a task that has a waiting run
of the same change; it SHALL hold the change with the reason "waits on RUN"
and go on with other changes. An ask of the same change, task and shape
raised by another run SHALL be folded into the open inbox item, which SHALL
show how many times it was raised and when last.

#### Scenario: a restart meets a parked task {#coding-loop/FR-363/S1}
- **GIVEN** change X whose task 2.1 has a waiting run R with an overflow ask
- **WHEN** a new loop run that includes X starts
- **THEN** no session starts on X, the run records X as held waiting on R, and the other changes of the run proceed

#### Scenario: a repeat is folded {#coding-loop/FR-363/S2}
- **GIVEN** an open item for X, task 2.1 and an overflow ask, and a run from before this change that raised the same shape again
- **WHEN** the second ask is recorded
- **THEN** the inbox holds one item for it, raised twice, with the later time

#### Scenario: an answered task runs again {#coding-loop/FR-363/S3}
- **GIVEN** the waiting run R of X task 2.1 is answered with "split"
- **WHEN** the next loop run starts
- **THEN** X is not held for R

### Requirement: `coding-loop/FR-364` - rule-shaped asks are answered by the platform

A base-conflict ask SHALL be answered by the platform when every conflicted
path has a merge driver declared in `.gitattributes` or a writer that
regenerates it, or is a lock file that the base changed and the branch did
not: the platform SHALL merge the base into the branch in a throwaway
worktree with those drivers and writers (taking the base's lock file and
refetching dependencies), run the product's commit gate there, and on a
green gate answer the run with the merge commit. A gate that fails, or any
other conflicted path, SHALL leave the ask for its addressee with the
attempt named. Every rule answer SHALL append an audit row naming the rule,
the paths and the merge commit.

#### Scenario: append-only paths {#coding-loop/FR-364/S1}
- **GIVEN** a base-conflict ask on `docs/measurements.md` and a `CHANGELOG.md`, both with `merge=union`
- **WHEN** the platform reads the ask
- **THEN** it merges, the gate is green, the run is answered with the merge commit, and an audit row names the union rule

#### Scenario: a moved dependency pin {#coding-loop/FR-364/S2}
- **GIVEN** a base-conflict ask only in `mix.lock`, which the base changed and the branch did not
- **WHEN** the platform reads the ask
- **THEN** the merge takes the base's lock, dependencies are refetched, and the run is answered when the gate is green

#### Scenario: a code conflict stays {#coding-loop/FR-364/S3}
- **GIVEN** a base-conflict ask on `lib/lagrange/loop/runner.ex` and `docs/measurements.md`
- **WHEN** the platform reads the ask
- **THEN** it answers nothing, and the item says no rule covers `runner.ex`

#### Scenario: a red gate after a rule merge {#coding-loop/FR-364/S4}
- **GIVEN** a union-only conflict whose merged tree fails the commit gate
- **WHEN** the gate ends
- **THEN** the ask stays open, the item names the merge attempt and the failed step, and the branch is unchanged
