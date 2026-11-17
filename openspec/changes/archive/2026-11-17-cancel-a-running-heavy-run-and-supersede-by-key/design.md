## Context

`Queue.cancel/2` handles `queued` only. A running ticket holds `pid` (the
runner BEAM), and `Runner.execute/2` runs the command in a Port; the
port's OS pid is not recorded. The command (`mix prepush`) forks BEAMs and
shells, so the runner's pid is not the tree. The seat is released by the
runner when the command ends (`release.()`); a runner that dies leaves a
`lost` ticket, mended by `tend/2`.

## Decisions

### D1. Record the command's pid, cancel from the outside

On admission the runner writes `command_pid` into the running ticket,
under the queue lock. `cancel` on a running ticket, under the lock, sets
`cancelling: true` and the note in the ticket and the log, and reads the
pids. Outside the lock it stops the tree and waits for the runner.

### D2. Stop the tree

The tree is the command pid and its descendants, read from `ps -A -o
pid=,ppid=` before the first signal and again before KILL, so a child
started during the grace is named too. A process orphaned to parent 1
before the cancel is not a descendant and is not stopped; a command that
detaches work on purpose owns its cleanup. TERM goes to all, leaves first; the
survivors get KILL after 10 s (`@kill_grace_ms`), as the timeout path
does. Tools needed: `ps` and `kill`, both on the Mac and the hosts.

### D3. The runner finishes the ticket

The runner's collect loop sees the exit status, the runner releases the
seat, and its final write keeps `exit: 130` and the note when the ticket
says `cancelling`. Cancel then returns `:ok` once the ticket is `ended`,
at most 15 s after the signal. If the runner has not ended by then,
cancel kills the runner pid (the runner holds the seat, so this frees it) and writes `ended` 130 itself, so a stuck runner never holds
the seat longer than the grace.

### D4. A race with the end

A run that ends between the cancel's read and its signal is `ended` by its
own exit. Cancel answers `:ok` with no change; the ticket keeps the run's
own exit code.

### D5. Supersede by key

`enqueue(command, supersede: true, ...)` runs, under the queue lock and
before `record/4`, the same walk `supersede/4` does, over tickets whose
state is `queued` or `running` and whose `command` equals the new command
and whose `root` equals the new `root` or whose `branch` equals the new
branch, other than `main` or nil. Each is cancelled through D1 to D3 with
the note `superseded by <new id>`. The new id is made first, so the note
names it. Cancelling a running run waits outside the lock, so the new run
is recorded at once and its runner waits for the seat as any other.

### D6. CLI

`mix gatehouse.heavy enqueue --supersede ...` and `cancel ID` for a
running run. `--supersede` with neither `--branch` nor a worktree root
supersedes nothing and is not an error.

## Risks

- A `ps` that lists nothing (a sandbox): the tree is then the command pid
  alone and the survivors are KILLed through the runner pid; the grace
  bounds the cost.
