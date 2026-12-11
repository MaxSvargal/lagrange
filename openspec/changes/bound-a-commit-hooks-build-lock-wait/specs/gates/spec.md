## ADDED Requirements

### Requirement: `testing/FR-2141` - a commit hook's steps end with their commit

The `pre-commit` hook SHALL run each step it starts (the guards of `testing/FR-2064`, and `gatehouse.run precommit` of `testing/FR-1344`) in a process group of its own. It SHALL record the pid of the git process that ran it. When that process is gone, or when the hook receives `SIGHUP`, `SIGINT` or `SIGTERM`, the hook SHALL send `SIGTERM` to the step's group, then `SIGKILL` to whatever remains after 5 seconds, and SHALL exit non-zero without making the commit. The step's group SHALL include every process the step started, a nested `mix` included.

#### Scenario: the killed commit leaves no step {#testing/FR-2141/S1}
- **GIVEN** a fixture checkout with the gatehouse hooks on branch `lane/x`, whose `readonly` step runs a nested `mix` that blocks until signalled
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=agent` and the git process is killed with `SIGKILL` while the step runs
- **THEN** within 10 seconds no process of the step's group remains, the build lock is free, and no commit is made

#### Scenario: a terminated hook ends its step {#testing/FR-2141/S2}
- **GIVEN** the checkout of S1
- **WHEN** the hook receives `SIGTERM` while the step runs
- **THEN** the hook exits non-zero within 10 seconds, no process of the step's group remains and no commit is made

### Requirement: `testing/FR-2142` - a commit hook's step waits on a held build lock a bounded time and names the holder

When a step the `pre-commit` hook runs has printed Mix's `Waiting for lock on the build directory (held by process P)` line, with no output after it, for `GATEHOUSE_LOCK_WAIT_S` seconds (default 300), the hook SHALL end the step's group as in `testing/FR-2141`. It SHALL then refuse the commit as an `environment` end of `testing/FR-1344` (exit 75, no verdict recorded). The refusal SHALL name P, P's command line, its age, its working directory and whether P's parent is alive. When P's parent is gone (P is a leftover), the fix line SHALL read `kill <P>`. Otherwise the fix SHALL say to wait for P's run or retry. The hook SHALL never signal P. A step whose output moves on after the waiting line SHALL run on, unbounded by this rule.

#### Scenario: a leftover holder is named and the commit is refused {#testing/FR-2142/S1}
- **GIVEN** a fixture checkout with the gatehouse hooks on branch `lane/x`, a `mix` process P holding the checkout's build lock whose parent has exited, and `GATEHOUSE_LOCK_WAIT_S=5`
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** the hook exits 75 within 20 seconds, its output names P's pid, command line, age and working directory, says P's parent is gone and gives `kill <P>`, P still runs, and no commit is made

#### Scenario: a live holder is named without a kill {#testing/FR-2142/S2}
- **GIVEN** the checkout of S1 whose holder P has a live parent
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** the hook exits 75, names P and its live parent, and its fix line holds no `kill`

#### Scenario: a lock freed within the bound lets the commit on {#testing/FR-2142/S3}
- **GIVEN** the checkout of S1 whose holder P frees the lock after 2 seconds, and `GATEHOUSE_LOCK_WAIT_S=5`
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** the guards run and the commit is made

### Requirement: `testing/FR-2143` - a step re-run in the gate environment holds no build lock while its child runs

When `Gatehouse.Gates.in_gate_env/4` re-runs a task in the project's gate environment, the parent process SHALL hold no build lock of any environment while the child runs. A second `mix` command started in the parent's environment during the child's run SHALL take the build lock without waiting on the parent.

#### Scenario: the parent does not block its own environment {#testing/FR-2143/S1}
- **GIVEN** a fixture project whose gate environment differs from its default, and a task run through `in_gate_env/4` whose child blocks until signalled
- **WHEN** a `mix compile` starts in the parent's environment while the child runs
- **THEN** it prints no `Waiting for lock on the build directory` line and exits 0
