## ADDED Requirements

### Requirement: `coding-loop/FR-813` - a turn that moved nothing closes no task

The runner SHALL NOT close a task on a turn that made no edit and left the
worktree's tree as the task began, unless the task's line carries a
`{no-behavior:}` marker or its text begins `Run `. Such a turn SHALL park
the run with the ask `blocked: task ID: the turn changed nothing:` followed
by the first line of the closing note's `done`, keep no commit and tick
nothing.

#### Scenario: a no-edit turn on a behaviour task parks {#coding-loop/FR-813/S1}
- **GIVEN** a change whose task 2.1 adds a module, and a scripted coder turn that edits nothing and closes with `done: "I changed nothing."` on a tree whose check passes
- **WHEN** the runner finishes the turn
- **THEN** the run is waiting with the ask `blocked: task 2.1: the turn changed nothing: I changed nothing.`, the branch holds no new commit and task 2.1 is not ticked

#### Scenario: a gate task closes without an edit {#coding-loop/FR-813/S2}
- **GIVEN** a change whose task 5.1 reads `Run mix precommit and openspec validate X --strict.`, and a scripted turn that edits nothing on a passing tree
- **WHEN** the runner finishes the turn
- **THEN** task 5.1 is ticked and committed

#### Scenario: a no-behavior task closes without an edit {#coding-loop/FR-813/S3}
- **GIVEN** a task carrying `{no-behavior: record only}` and a scripted turn that edits nothing on a passing tree
- **WHEN** the runner finishes the turn
- **THEN** the task is ticked and committed

### Requirement: `coding-loop/FR-814` - a finding is keyed by file, line and message

The repair ladder SHALL key a finding by its file, line and message. A
finding with an empty message in a file the change's diff against its base
does not touch SHALL NOT count toward the task's repeated findings; the run
SHALL park with the machine's ask, as an environment red does.

#### Scenario: three timeouts outside the change park as the machine's {#coding-loop/FR-814/S1}
- **GIVEN** a change that touches only `packages/p/lib/a.ex`, and a scripted gate that fails three times with an empty-message finding in `test/gates/group_kill_test.exs`
- **WHEN** the runner runs the task
- **THEN** the run is waiting with an ask that begins `the machine failed the gate`, and no verdict reads `one finding failed three times`

#### Scenario: a timeout in the change's own test still counts {#coding-loop/FR-814/S2}
- **GIVEN** a change that adds `packages/p/test/a_test.exs`, and a scripted gate that fails three times with an empty-message finding at `packages/p/test/a_test.exs:12`
- **WHEN** the runner runs the task
- **THEN** the run stalls with `one finding failed three times` naming that file and line

### Requirement: `coding-loop/FR-815` - an answer that converges a change's last task finishes it

When an answer converges a task and every task of the change is then
ticked on its branch, the runner SHALL run the change's finish gate and its
landing as a run that converged its last task does, and SHALL record
`loop_ended` with the resulting outcome on the run's loop.

#### Scenario: the last answered task lands its change {#coding-loop/FR-815/S1}
- **GIVEN** a loop whose change has tasks 1.1 and 2.1, 2.1 converged and 1.1 waiting, and a fake land step
- **WHEN** 1.1 is answered and its scripted turn converges
- **THEN** a `finish_gate` event is recorded for the change, the land step is called with its branch, and the loop's last event is `loop_ended` with the outcome the finish returned

#### Scenario: an answer with tasks still open does not finish {#coding-loop/FR-815/S2}
- **GIVEN** the same loop with task 3.1 still open
- **WHEN** 1.1 is answered and converges
- **THEN** no `finish_gate` event is recorded and the land step is not called

### Requirement: `coding-loop/FR-816` - a blocked run yields to the tasks it names

When a waiting run's ask begins `blocked:` and names `task N` for tasks of
its own change that are open, the hold of `coding-loop/FR-363` SHALL cover
the waiting task and the tasks after it, and SHALL NOT cover the named
tasks. When every named task has converged, the runner SHALL answer the
waiting run with `the tasks it names converged:` and their ids.

#### Scenario: the named earlier task runs {#coding-loop/FR-816/S1}
- **GIVEN** change X whose task 3.2 has a waiting run with the ask `blocked: task 3.2: needs seed!/3 (task 3.1) and assert_tenant_required/2 (task 1.3)`, and tasks 1.3 and 3.1 open
- **WHEN** a new loop run of X starts
- **THEN** a session starts on task 1.3, and the run records X held from 3.2 on

#### Scenario: the waiting run is answered once its tasks converge {#coding-loop/FR-816/S2}
- **GIVEN** the same change, where tasks 1.3 and 3.1 converge in the run
- **WHEN** the run reaches task 3.2
- **THEN** the waiting run of 3.2 is answered with `the tasks it names converged: 1.3, 3.1` and a session starts on 3.2

#### Scenario: an ask that names no task keeps the hold {#coding-loop/FR-816/S3}
- **GIVEN** change X whose task 2.2 has a waiting run with the ask `blocked: task 2.2: change y has not landed`
- **WHEN** a new loop run of X starts
- **THEN** no session starts on X, as `coding-loop/FR-363/S1` holds
