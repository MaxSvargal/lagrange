## ADDED Requirements

### Requirement: `coding-loop/FR-610` - `--from` is refused when its loop has no branch for a change

`mix lagrange.loop run CHANGE... --from LOOP` SHALL check, before it records
a loop, that a branch of `LOOP` exists for each named change. When one is
missing it SHALL exit non-zero with a message naming the loop, the missing
branch and the same command without `--from`, and SHALL record no loop.

#### Scenario: a loop that never made its branch {#coding-loop/FR-610/S1}
- **GIVEN** a loop `3dcd7651` of change `c` whose branch `loop/c/3dcd7651` does not exist
- **WHEN** `run c --from 3dcd7651` starts
- **THEN** it exits non-zero naming `3dcd7651`, `loop/c/3dcd7651` and `mix lagrange.loop run c`, and the store holds no new loop

### Requirement: `coding-loop/FR-640` - a change that arrives with every task ticked takes the finish gate

A change whose tasks are all ticked when a run starts SHALL be graded by the
finish gate before its archive, with the same outcome rules as a change
whose last task converged in the run, and SHALL record its `finish_gate`
row.

#### Scenario: a resumed finished change is graded before its archive {#coding-loop/FR-640/S1}
- **GIVEN** a change whose every task is ticked on the branch a run resumes from, and a finish gate stub that fails
- **WHEN** the run starts
- **THEN** a `finish_gate` row with `passed: false` is recorded and no archive commit is made

### Requirement: `coding-loop/FR-641` - a red finish gate repairs agent-owned steps or parks with an ask

When the finish gate fails and every failing step is owned by the agent, the
runner SHALL give the coder a repair turn naming the steps and their fixes,
up to the config's `repairs`, and grade again. When a failing step is owned
by someone else, or the repairs are spent, the run SHALL park with an ask
that names the failing steps and the gate log, so the inbox lists it.

#### Scenario: an agent-owned red gets a repair turn {#coding-loop/FR-641/S1}
- **GIVEN** a converged change, `repairs: 2`, and a finish gate stub failing `lint.comments` (owner `agent`) once and then passing
- **WHEN** the change finishes
- **THEN** one `repair` row precedes a second `finish_gate` row with `passed: true`

#### Scenario: spent repairs park with an ask {#coding-loop/FR-641/S2}
- **GIVEN** the change of S1 and a finish gate stub that always fails `lint.comments`
- **WHEN** the change finishes
- **THEN** after two repair rounds the run is `waiting` and its ask names `lint.comments` and the gate log

### Requirement: `coding-loop/FR-642` - a refused archive commit parks the run

When the archive commit is refused (a hook or git exits non-zero), the
runner SHALL undo the archive, record an `archive_refused` row with the last
40 lines of the output, and park the run with an ask naming the log. It
SHALL NOT raise.

#### Scenario: a hook refuses the archive {#coding-loop/FR-642/S1}
- **GIVEN** a converged change whose finish gate passes and a pre-commit hook that exits 1
- **WHEN** the runner archives it
- **THEN** the worktree holds the change unarchived and clean, an `archive_refused` row is recorded, the run is `waiting`, and the runner exits normally

### Requirement: `coding-loop/FR-643` - build output in a commit is a finding

The task check and the archive SHALL report each path a commit adds that has
a `_build`, `deps` or `node_modules` directory at any depth or ends in
`.beam`, as one agent-owned finding naming the paths.

#### Scenario: a fixture's build lands in a task commit {#coding-loop/FR-643/S1}
- **GIVEN** a task commit adding `apps/a/test/support/pkg/_build/test/lib/pkg/ebin/pkg.app` and a source file
- **WHEN** the task is checked
- **THEN** the check fails with one agent-owned finding naming the `_build` path and not the source file

### Requirement: `coding-loop/FR-644` - scenarios with no keyed test are found at the last task

When the last open task of a change is checked, the check SHALL report each
scenario id of the change's spec deltas that no test is keyed by, as an
agent-owned finding naming the ids.

#### Scenario: the last task leaves two scenarios unkeyed {#coding-loop/FR-644/S1}
- **GIVEN** a change whose delta holds `x/FR-1/S1` and `x/FR-1/S2`, a test tagged `scenario: "x/FR-1/S1"`, and one open task
- **WHEN** that task is checked
- **THEN** the check fails with a finding naming `x/FR-1/S2` only

### Requirement: `coding-loop/FR-645` - a product declares extra slot preparation

The loop config's `prepare:` (default `[]`) SHALL list mix commands, each a
list of arguments, that a slot runs after its `compile` when it is prepared.
The list SHALL enter the slot's preparation key, so a slot prepared under
another list is prepared again.

#### Scenario: assets are built when a slot is prepared {#coding-loop/FR-645/S1}
- **GIVEN** `prepare: [["assets.build"]]` and a `mix` stub that records its arguments
- **WHEN** a cold slot is prepared
- **THEN** the stub ran `deps.get`, `compile`, `assets.build` in that order

#### Scenario: a changed list re-prepares {#coding-loop/FR-645/S2}
- **GIVEN** a slot prepared with `prepare: []`
- **WHEN** a loop takes it with `prepare: [["assets.build"]]`
- **THEN** the slot is prepared again and runs `assets.build`
