## ADDED Requirements

### Requirement: `coding-loop/FR-10471` - an environment fault at the commit is retried as one at the check

When the runner's commit is refused by the environment (`harness`, `slot`, `not_ready` or `build_race`), the runner SHALL make the commit again under the rule and the bound of the turn's check (`coding-loop/FR-1943`), recording a `harness_retry` event for each try and no ask. A refusal past the retries SHALL park the run with kind `harness` and one ask that names the retries and one cause.

#### Scenario: a fault that clears {#coding-loop/FR-10471/S1}
- **GIVEN** a `pre-commit` hook that refuses twice because the worktree's dependencies are not ready, then passes
- **WHEN** the runner commits the task
- **THEN** the task converges with two `harness_retry` events and no park

#### Scenario: a fault that stays {#coding-loop/FR-10471/S2}
- **GIVEN** a `pre-commit` hook that always refuses for that cause
- **WHEN** the runner commits the task
- **THEN** the run parks with kind `harness`, two `harness_retry` events and an ask that ends with `retried 2 times; cause: slot`

### Requirement: `coding-loop/FR-10472` - a machine park resumes in a live loop and asks once its tries are spent

The watch SHALL resume a run parked with kind `harness` that no restart of its change reaches, because its loop lives or its change also waits on another ask, by recording the answer `resume` as `rule:machine` after the backoff and within the tries of `coding-loop/FR-10465`. A `harness` park SHALL open no inbox item before its tries are spent; then the item `machine:CAUSE` SHALL name it.

#### Scenario: a park in a live loop {#coding-loop/FR-10472/S1}
- **GIVEN** a live loop with a run parked with kind `harness`
- **WHEN** the watch ticks at once, 16 minutes later, and again after two such tries
- **THEN** the first tick records nothing, the second records `resume` by `rule:machine`, and the last opens one orchestrator item `machine:harness`

#### Scenario: a park beside an agent's ask {#coding-loop/FR-10472/S2}
- **GIVEN** a change with one run parked with kind `harness` and one on an agent's ask
- **WHEN** the watch ticks 16 minutes later
- **THEN** the `harness` run is resumed and the agent's ask waits

### Requirement: `coding-loop/FR-10473` - a slot waited for is not free, and a live loop takes its own answers

The watch SHALL count a slot that a started loop, a started answer or a waiting repair of main still waits for as taken, and SHALL start no code loop, no answer and no repair of main while the pool has no free slot. The wait reason SHALL name the count of waiting starts. The recorded answer of a run whose loop lives SHALL be taken by that loop between its tasks, in the slot it holds.

#### Scenario: a started loop still waits for the slot {#coding-loop/FR-10473/S1}
- **GIVEN** a pool of 2 slots, one held and one waited for by a live loop
- **WHEN** the watch ticks with a startable change
- **THEN** nothing starts and the reason ends with `1 due to a waiting start`

#### Scenario: a recorded answer {#coding-loop/FR-10473/S2}
- **GIVEN** a recorded answer of an ended loop's run and a startable change
- **WHEN** the watch ticks with a full pool, then with one free slot
- **THEN** the first tick starts nothing and the second starts the answer and not the change

#### Scenario: a repair of main {#coding-loop/FR-10473/S3}
- **GIVEN** a red main and a full pool
- **WHEN** the watch ticks, a slot is returned, and the watch ticks again
- **THEN** the repair's item says it waits for a slot, then the repair starts and no change does

#### Scenario: an answer for a run of a living loop {#coding-loop/FR-10473/S4}
- **GIVEN** a loop in a pool of one slot whose first task is parked and answered while its second runs
- **WHEN** the second task ends
- **THEN** the loop resumes the first task in its slot, both converge, and no `slot_waiting` event is recorded

### Requirement: `coding-loop/FR-10474` - a wait for the lander or a slot is not a hung turn

A live run unit whose loop's newest event is its wait for the lander or for a slot SHALL be excused as one under a `load:` hold is, up to the silence bound of `coding-loop/FR-1993`.

#### Scenario: a task in the land queue {#coding-loop/FR-10474/S1}
- **GIVEN** a live run silent past `limit_wait`, inside the silence bound, with no agent process, whose newest event is `task_land_queued`
- **WHEN** the watch ticks, `task_landed` is recorded, and the watch ticks again
- **THEN** the loop is left alone by the first tick and ended by the second

### Requirement: `coding-loop/FR-10475` - an unbuilt native dependency is compiled once before a worktree is refused

When the readiness check of `coding-loop/FR-833` finds a native dependency without its built library, it SHALL run that finding's own fix once in the worktree, check again, and refuse only what is left.

#### Scenario: the compile mends it {#coding-loop/FR-10475/S1}
- **GIVEN** a worktree whose native dependency has no shared object, and a compile that builds it
- **WHEN** the worktree is checked
- **THEN** the compile runs once and the worktree is ready

#### Scenario: the compile does not mend it {#coding-loop/FR-10475/S2}
- **GIVEN** the same worktree and a compile that builds nothing
- **WHEN** the worktree is checked
- **THEN** the compile runs once and the worktree is refused as `not_ready`, naming the dependency
