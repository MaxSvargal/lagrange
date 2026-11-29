## ADDED Requirements

### Requirement: `coding-loop/FR-826` - a refused runner commit is judged by its cause

When the runner's commit of a task fails, the runner SHALL read the commit's output in this order: a line `Unable to create '...index.lock': File exists` SHALL make the runner wait 30 s and commit once more, and a second such failure SHALL park the run as the machine fault `git_lock` naming the lock file; a stale build named as `coding-loop/FR-745` names it SHALL take that path; otherwise the output SHALL be read by `Gate.parse/2`, and an `environment` kind SHALL park the run as that machine fault, agent findings SHALL resume the coder as a red check's findings do, and person findings SHALL park for a person. Only an output that names no step SHALL park with the `subject:` ask of `coding-loop/FR-606`.

#### Scenario: a held index lock is not the hook {#coding-loop/FR-826/S1}
- **GIVEN** a worktree whose git dir holds an `index.lock` that stays for the whole test
- **WHEN** the runner commits a task whose check passed
- **THEN** it tries twice 30 s apart on the fake clock, and the run waits with an ask beginning `the machine failed the gate (git_lock)` that names the lock file, and no ask holds `subject:`

#### Scenario: a lock that clears lets the second commit through {#coding-loop/FR-826/S2}
- **GIVEN** the worktree of S1 whose lock is removed during the 30 s wait
- **WHEN** the runner commits the task
- **THEN** the second commit succeeds and the task closes

#### Scenario: a hook red that names a step resumes the coder {#coding-loop/FR-826/S3}
- **GIVEN** a pre-commit hook that prints the step line `{"name":"credo","status":"failed","owner":"agent","findings":[{"file":"lib/a.ex","line":3,"message":"m"}]}` and exits 1
- **WHEN** the runner commits a task whose check passed
- **THEN** the coder's next prompt holds `lib/a.ex:3` and no inbox item asks for a subject

#### Scenario: a hook red of the machine parks as the machine {#coding-loop/FR-826/S4}
- **GIVEN** a pre-commit hook that prints a step line with `"status":"environment","kind":"disk"` and exits 1
- **WHEN** the runner commits a task whose check passed
- **THEN** the run waits with an ask beginning `the machine failed the gate (disk)`

### Requirement: `coding-loop/FR-827` - a task commit records the tree it checked and the tree it committed

The `closed` event of a task, and the `verdict` event of a refused commit, SHALL carry `checked_tree`, the tree the passing check ran on, and `commit_tree`, the tree the runner committed or tried to commit. When the two differ, the event SHALL carry `differs`, the paths that differ between them.

#### Scenario: a tick only adds tasks.md {#coding-loop/FR-827/S1}
- **GIVEN** a coder turn that leaves its task open in `tasks.md` and passes its check
- **WHEN** the runner ticks the task and commits it
- **THEN** the `closed` event's `checked_tree` and `commit_tree` differ and `differs` is the change's `tasks.md` alone

#### Scenario: a ticked turn commits the checked tree {#coding-loop/FR-827/S2}
- **GIVEN** a coder turn that ticks its task itself and passes its check
- **WHEN** the runner commits it
- **THEN** `checked_tree` equals `commit_tree` and the event carries no `differs`
