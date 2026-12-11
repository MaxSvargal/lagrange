## Context

The `pre-commit` hook (`packages/gatehouse/priv/githooks/pre-commit`) is POSIX `sh`. For an agent on a lane, it runs `mix gatehouse.step readonly` and `mix gatehouse.step test_integrity` (`testing/FR-2064`). Otherwise it runs `mix gatehouse.run precommit --tree` (`testing/FR-1344`). Each `gatehouse.step` re-runs itself under `MIX_ENV` of the gate environment through `Gatehouse.Gates.in_gate_env/4`, so a step is two BEAMs.

Git does not forward a signal it receives to its hook. A `timeout` or a harness that kills the git process leaves the hook and its steps running, reparented to launchd.

## Decisions

### D1. A watcher in the hook, not in each step

The hook starts each step through a small `sh` function. It puts the step in its own process group with `set -m`, or on macOS `perl -e 'setpgrp; exec @ARGV'`, since there is no `setsid(1)`. A background watcher polls every second for two conditions: whether the hook's parent git pid is alive (`kill -0 $PPID`, recorded at hook start), and how old the last line of the step's output is. `trap` on `HUP INT TERM` ends the group the same way. The steps stay unaware of it, so the rule holds for any step a product adds.

### D2. The lock line is Mix's own

Mix prints `Waiting for lock on the build directory (held by process P)` before it blocks. The watcher reads the step's output through a FIFO, as the hook already copies it to its log. When that is the last line and it is `GATEHOUSE_LOCK_WAIT_S` old, the watcher ends the group. It then describes P with `ps -o pid=,ppid=,etime=,command= -p P` and `lsof -a -p P -d cwd -Fn`. A `ppid` of 1 is reported as "parent gone". The fix line comes from `fix-line pre_commit.build_lock`.

### D3. Fail closed, never reap

Exit 75 is the `environment` end that `testing/FR-1344` already defines. It refuses an actor's commit and records no verdict. Killing P is left to the reader: a holder can be another session's live run, and the hook cannot tell a slow holder from a stuck one.

### D4. `in_gate_env/4` releases before it re-runs

What the parent BEAM holds while `System.cmd/3` runs its child is the subject of task 1.3. That task first reproduces the 2026-12-11 hold in `gates_gate_env_lock_test.exs`, and only then decides the code. If Mix holds the lock across the task, the re-run moves ahead of the parent's compile: `in_gate_env/4` decides the environment from `mix.exs` alone, before `Mix.Task.run("compile")`.

## Risks

- A step that legitimately waits more than 5 minutes for a lock taken by a live sibling run is refused. The refusal names the sibling, and `GATEHOUSE_LOCK_WAIT_S` raises the bound for a slow host.
- The polling watcher adds one `sh` process per step. That is negligible beside two BEAMs.

## Forward review

### Related changes

- `gate-a-lane-once-at-hand-back` (`testing/FR-2064`, approved): its two lane guards are the steps this change bounds first.
- `coding-loop/FR-450` (private build for a read-only command): left for loop commands. A later change may declare the hook's guards read-only.
- `testing/FR-1067` (a session hook's background work in its own group): the same process-group mechanism, used here to end the work, not to keep it.

### Options

Two-way door: `GATEHOUSE_LOCK_WAIT_S` raises the bound, and removing the watcher restores today's unbounded wait. Rejected options: a private `_build` copy per guard, which costs gigabytes and minutes at this load; and reaping the holder in the hook, which could kill another session's live run (D3).

### Load and time budget

One `sh` watcher per step, waking once a second. A step that is not waiting on a lock pays nothing more. A refused attempt costs at most `GATEHOUSE_LOCK_WAIT_S` plus 5 seconds.

### Complexity

One `sh` function and one watcher in `pre-commit`, one `fix-line` entry, and at most one reordering in `in_gate_env/4`.

### Resource bounds

At most one watcher per running step. The watcher's FIFO lives under the git directory and is removed when the step ends.

### Recursion and re-entry

A commit made by a step (`GATEHOUSE_IN_HOOK` set) runs no gate today and starts no watcher. A nested `mix` belongs to the step's group, so ending the group ends it.

### Failure and degraded mode

When `ps` or `lsof` cannot describe the holder, the refusal still names P and says it could not be described. Exit 75 is unchanged. A watcher that dies leaves the step unbounded, as on the base, and the hook's log names it.

### Security and tenancy

The hook signals only the process group it created. It never signals the holder or any process outside the commit's checkout.

### Public interface

New environment variable `GATEHOUSE_LOCK_WAIT_S` (seconds, default 300), and a new fix line `pre_commit.build_lock`. Refusal exit code 75 is unchanged.

### Observability

The refusal and the hook's log name the holder's pid, command, age, working directory and parent. A step ended because its git process is gone leaves one line in `gatehouse-commit.log`.

### Second and third step

Apply the same bound to `mix gatehouse.run` outside the hook, and record each refusal as a friction row so the watch can alert on repeated leftover holders.
