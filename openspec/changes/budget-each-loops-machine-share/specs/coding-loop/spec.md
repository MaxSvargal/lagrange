## ADDED Requirements

### Requirement: `coding-loop/FR-176` - a loop worktree starts from the tenant's prepared build

The loop SHALL keep the base checkout it cuts worktrees from prepared in
`MIX_ENV=test`, with the stamp of `testing/FR-1045` naming the lock it
was prepared for, and SHALL prepare it again before cutting a worktree
when its stamp's lock differs from the base's. Before preparing a new
worktree, the loop SHALL copy the base checkout's `deps` and `_build`
into it with a copy-on-write clone where the filesystem has one and a
plain copy where not, and SHALL record which in the run event. Every
worktree of one loop SHALL run with one `HEX_HOME` and one `MIX_HOME`
under the loop's state directory. A worktree whose stamp names another
lock than its own `mix.lock` SHALL be prepared cold.

#### Scenario: the second worktree reuses the build {#coding-loop/FR-176/S1}
- **GIVEN** a prepared base checkout whose stamp matches `mix.lock`
- **WHEN** the loop cuts a worktree for a change that touches one module
- **THEN** `deps.get` fetches nothing, `compile` compiles that module and those that depend on it, and the run event names the clone kind

#### Scenario: the lock moved {#coding-loop/FR-176/S2}
- **GIVEN** the base's `mix.lock` changed since its stamp
- **WHEN** the loop cuts a worktree
- **THEN** it first prepares the base checkout, and the worktree's stamp names the new lock

#### Scenario: a filesystem without clones {#coding-loop/FR-176/S3}
- **GIVEN** a worktree directory on ext4
- **WHEN** the loop cuts a worktree
- **THEN** it copies `deps` and `_build`, the run event names `copy`, and the worktree prepares as in S1

### Requirement: `coding-loop/FR-177` - the loop keeps its worktrees within retention

`loop: [retention: [parked_days:, interrupted_days:]]` (defaults 14 and
3) SHALL bound how long a parked or interrupted run keeps its build: at
each start the loop SHALL remove `deps` and `_build` from the worktree of
a run parked longer than `parked_days` or interrupted longer than
`interrupted_days`, keeping its source, branch and parked refs, so
`--from` continues it after preparing as `coding-loop/FR-176` does. The
watch SHALL run `gc` (`coding-loop/FR-026`) once per base commit. Under
a `disk` hold (`deployment/FR-242`) the loop SHALL remove builds of
parked and interrupted runs oldest first, regardless of age, until
usage falls below 80% of the limit, and SHALL give the person an item
naming the largest remaining worktrees when it cannot. Retention SHALL
never touch a live run or a branch the loop did not make, and each
removal SHALL be a run event with the bytes freed.

#### Scenario: an old parked run sheds its build {#coding-loop/FR-177/S1}
- **GIVEN** a run parked 15 days ago with `parked_days: 14`
- **WHEN** the loop starts its next change
- **THEN** the parked worktree has no `deps` or `_build`, its branch and parked refs remain, and the run event names the bytes freed

#### Scenario: continuing a shed run {#coding-loop/FR-177/S2}
- **GIVEN** the run of S1
- **WHEN** a person continues it with `--from`
- **THEN** its worktree is prepared from the base as `coding-loop/FR-176/S1` and the run continues at its parked task

#### Scenario: pressure removes the oldest first {#coding-loop/FR-177/S3}
- **GIVEN** a `disk` hold and three parked runs aged 2, 5 and 9 days, each holding 1 GB of build, with 1.5 GB to free
- **WHEN** retention runs
- **THEN** the builds of the 9-day and the 5-day runs are removed and the 2-day run keeps its build

#### Scenario: a live run is never touched {#coding-loop/FR-177/S4}
- **GIVEN** a `disk` hold and only a live run's worktree
- **WHEN** retention runs
- **THEN** nothing is removed and the person gets an item naming the live worktree's size
