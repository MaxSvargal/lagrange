## Evidence

MEASURED 2026-12-17 on a 14-core, 36 GiB workstation. The RESHER precommit
log for PID 71285 selected 18 files. Its plan gave one slot from 7.4 GiB
available, 3.6 GiB reserve and 2 GiB per lane. The last heartbeat at 1164 s
still listed the first lane running, with no lane log. A later sample saw
listeners on 47049 and 47050 while a fresh plan saw only 47049. The samples
do not establish how many times the first port changed hands.

MEASURED 2026-12-17 in two isolated VMs sharing one pinned test port.
Hold the first VM inside a lane, start the other and wait for its wait
note, then release the holder and immediately request four more lanes
of 55 ms each from that VM. With the RESHER pin `9d4aec8103`, the
waiting lane started fifth on all three trials. With this change it
started first on all three. This measures overtaking. It does not
predict an end-to-end time saving.

## Decisions

1. Keep the queue of whole runs (`testing/FR-1277`), the gate shares
   (`gates/FR-057`) and the local pool (`testing/FR-1242`) intact. A light
   precommit reaches the machine ports through its affected lanes. The old
   200 ms bind loop gave the next lane of the incumbent a fresh try before
   the older waiter woke. The load timeout of `testing/FR-2076` covers the
   local pool, upstream of this wait.
2. A contended lane joins the existing scoped seat list. Each earlier
   live ticket has first choice of one compatible free port. Separate
   products with the same port base and state directory share that order.
   Binding still decides exclusion. Read each OS process once per scan
   and reuse the heavy wait retry interval. Missing writable state loses
   ordering but keeps port exclusion. A dead process loses its ticket.
3. Keep the one-time plan of `testing/FR-1602` and the turn span of
   `testing/FR-1094`. Only the head, after waiting, can look beyond its
   planned ports. Reuse the memory formula on current free memory, with no
   credit for running VMs, and require both load averages below the existing
   ceiling. A pinned count stays exact. Check the full span before invoking
   the sole-lane exception below reserve. Increasing the pin would bypass
   that safeguard.
4. The local pool keeps its reservation, including the DB budget. Its
   progress line and guest board count the lane as waiting until admission.
   A worktree does not receive a pass for waiting or cancellation.

## Local precommit

The post-commit plugin worker (`testing/FR-1033`) judges a commit in
a shadow checkout. The parked loop (`coding-loop/FR-726`) can surrender
a remote slot. A local agent checking uncommitted changes has neither
a commit nor an immutable remote copy. Extending `gatehouse.quiet`
(`coding-loop/FR-1651`) gives that agent a handle without creating
a new scheduler.

By default run the ordinary alias once in the given worktree. Keep the tree fixed
during the check and work independently elsewhere. Serialize submission
through the existing events lock. Store the job under the common Git
directory and the exit code separately from untrusted command output.
A timeout ends only the wait. Reuse the existing verdict input digest
and add the job id to the pass. A pre-existing pass cannot prove that
the job finished, even on the same tree. Check at recording and again
at collection. A temporary edit reverted between hashes is undetectable,
so this is unsuitable for concurrent edits to that worktree.

With `--snapshot` the commit gate prepares a disposable checkout of the
submitted tree, including untracked files. Linked worktrees share the job
only if the submitted tree, HEAD, resolved base, mode, actor, environment,
platform path and verdict digest match. The dependencies are linked as
in the commit gate. Keep dependencies unchanged while the worker runs.
Unknown history or base restricts sharing to one checkout. The worker
removes only its own snapshot. A cached green must be acknowledged by
the gate for this job. Loop jobs already have a snapshot per task commit,
so a repeat submission joins the pending job in the existing worker.

On 2026-12-17 a status request with timeout zero waited for Mix's build
lock in RESHER before the task even started. The printed wait command
loads existing dependency paths. In a fixture with the lock held it
reached the missing-job check without releasing the lock. The actual
precommit still runs its ordinary dependency checks.

## Forward review

### Related changes

`size-the-machine-slots-from-free-memory` supplies the plan and reserve.
`admit-every-gate-run-through-one-seat` supplies scoped waiters. The loop's
`TaskGate.snapshot/2` already isolates committed tasks and returns their
verdict to the runner (`coding-loop/FR-2026`).

### Options

Two-way door: revert the consumer pin to restore legacy admission.
A second whole-run queue would serialize even cheap commands.

### Load and time budget

Only a contended head probes recovered room. Waiting requires no model
turns. The reader's timeout releases the reader and leaves the run intact.

### Complexity

One ordered scan of live waiters and the lane ports per retry. Reuse
the seat records, events lock and verdict input digest.

### Resource bounds

The local pool still accounts for cases and database connections.
The machine cap, load ceiling and explicit pins bound admission.
Before using an extra port require the planned capacity plus the higher
of the baseline and the lane's median peak. Keep the existing historical
test duration ordering and the database connection cap.

### Recursion and re-entry

A child inherits its lane port. The worker invokes the original alias.
Repeated submissions of a live job reuse its id.

### Failure and degraded mode

An unreadable wait list retains port exclusion. A missing worker exit
or a stale verdict returns 75. A failed gate retains its exit code.

### Security and tenancy

Jobs use the account's Git directory. The child command is fixed and
arguments are passed separately. Log text cannot certify a pass.

### Public interface

`mix gatehouse.quiet precommit --detach` prints a job id and its wait
command. Existing foreground commands keep their result semantics.

### Observability

A queued child appears under machine waits. Record admission delay in
milliseconds separately from child runtime and inspect the per-job log.

### Second and third step

Upgrade all runners that share ports after proving the release. Compare
concurrent runs on the same workload before changing any resource budget.

## Risks / Trade-offs

A running child retains its port until it finishes or dies. No deadline
can guarantee admission of another child while that work needs the last
slot. During rollout mixed versions have exclusion but partial fairness.
Measure the distribution of per-lane wait milliseconds separately from
execution on equal workloads. Track peak concurrent children, memory
pressure and time to first result before changing costs or reserves.
