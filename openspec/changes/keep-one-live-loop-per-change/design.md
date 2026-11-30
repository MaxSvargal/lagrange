## Context

`Lagrange.Loop.Store.Loop` (table `loops`) has `changes` as a string
array and `outcome` as a nil-able atom; `live` filters `is_nil(outcome)`.
Loops are created in `Watch.launch/7`, in `Runner.start/7` when no loop
is passed (a person's `run`), and in `Runner.refuse/5`, which creates a
loop and finishes it `refused` to hang a `refused_start` event on it.
They are finished in `Runner` (refuse, end of run) and in `Watch`
(`orphans/3`, `crashed/3`). The watch's claim (`Lagrange.Loop.Claims`,
`loop:<root>`) is per checkout, so it does not stop one watch from
starting a change twice. `TaskRun` already uses AshStateMachine.

`lagrange_engine` already solved the same problem for runs and threads,
and this change copies its patterns rather than its code:
- `packages/lagrange_engine/lib/lagrange/engine/run.ex`: the unique
  index `engine_runs_one_active_per_thread` on `thread_id` where the
  state is `running` or `awaiting_input`. A parked run still owns its
  thread.
- `packages/lagrange_engine/lib/lagrange/engine/stage_lease.ex`: a lease
  with a holder (`node()/boot id`) and an expiry, renewed while the
  stage runs, through query-based bulk updates that return a row count.
- `packages/lagrange_engine/lib/lagrange/engine/stage_leases.ex`: the
  lapsed-stage sweep that resumes or faults what a dead holder left.
- `packages/lagrange_engine/lib/lagrange/engine/cancellation.ex`: a
  refused move is classified and returned as an error, not raised.

## Goals / Non-Goals

**Goals:** the database refuses a second live loop of a change; a parked
loop keeps its change; a dead loop is found by its lease, not only by
its process id; a reaped loop cannot write after its successor started;
every loop state change goes through one allowed set of moves; a change
that keeps failing does not restart every tick.

**Non-Goals:** run-level leases; changes to the picker; moving the loop
onto `lagrange_engine` (far off, see `split-the-runner-by-responsibility`).

## Decisions

### D1. A lease row per change, held while running or waiting

`Lagrange.Loop.Store.Lease` (table `loop_leases`): `repo_root`, `change`,
`loop_id`, `holder`, `epoch`, `renewed_at`, `expires_at`, identity
`one_live_loop_per_change` on `[repo_root, change]`. The `Loop` `start`
action gets an `after_action` change that takes one lease per element
of `changes` inside the action's transaction. A duplicate key turns into
an `Ash.Error.Invalid` on `start` whose message names the change and the
holder, and the holder's ask when it is `waiting`, read from the
existing lease. The `finish` action's `after_action` gives the loop's
leases back when the new state is neither `running` nor `waiting`. This
is the engine's one-active-run-per-thread rule: `waiting` is the
engine's `awaiting_input`, and a parked run keeps its thread.

A `waiting` loop keeps its leases only while one of its task runs waits
or runs (SCR-002): on main `waiting` was a loop's last outcome, and no
code moved the row again once its runs converged, were withdrawn or
were reaped (110 of 174 waiting loops on `lagrange_loop_dev1` held no
waiting run on 2026-11-25). Each watch tick settles such a loop first:
it finishes it with the outcome of its newest run, which gives its
leases back. A withdrawal of a loop's last waiting run settles it the
same way. The watch starts at most one delivery per loop at a time, so
a second answer of the same loop waits for the next tick after the
first delivery ends, and `resume` never fences out a live delivery of
its own loop.

A start leaves out the changes a `waiting` loop holds (SCR-005, option
A): before `start`, `Runner.start/7` reads the leases of its changes
(`LoopMove.held_out/2`). Each change a `waiting` loop holds is left out
of the new loop and recorded `held` on it, naming that loop's open run
with the reason "waits on RUN", as `coding-loop/FR-363` records a parked
task; the loop starts over the rest and ends `waiting` as on main. A
change a `running` loop holds, or a start with no change left, goes to
`start` whole and is refused with the holder and, for a `waiting`
holder, its ask. The watch's own start (D3) does not take this path.
Alternatives:
- An exclusion constraint on `loops` over `changes`. Rejected: Postgres
  has no GiST operator class for `text[]` overlap without an extension.
- A read-then-write under an advisory lock. Rejected: the invariant
  would live in the callers, not the data layer.
- Giving the lease back on `waiting`. Rejected: the watch would start a
  fresh loop of a parked change, which is the duplicate this removes.

### D2. Refusal records without a key

`Runner.refuse/5` today creates a live loop and then finishes it. With
D1, that create would fail exactly when the refusal is about a live
loop. A `refused` create action records the row already in `refused` and
takes no lease, and `refuse/5` calls it instead of `start` plus
`finish`. After the changes a `waiting` loop holds are left out (D1),
`Runner.start/7` turns a lease refusal into `refuse/5` with the
error's text as the reason, so `run` prints it and exits with the
refused code.

### D3. The watch on a refusal

`Watch.launch/7` uses `Ash.create` and, on a lease error, records a
`start_refused` event with the change and holder and returns. The tick
goes on to its next change.

### D4. Loop states over a nil-able `outcome`

A running loop is stored with no outcome, and a row with no outcome
reads as `running` (SCR-001). One database serves loops on several code
versions: the RESHER loop's pin (6c7f0bad2) reads a live loop as
`is_nil(outcome)`, so a row written `running` would read as finished
there and every change it runs would start again each tick. `outcome`
therefore stays nil-able with no default, and its `one_of` gains
`:stopped`, the outcome of `coding-loop/FR-397`.

AshStateMachine refuses a state attribute with `allow_nil?: true` (its
`AddState` transformer), so `Loop` does not use it. A change module on
`park`, `resume` and `finish` holds the allowed moves, reading nil as
`running`: `park` from running to `:waiting`, `resume` from `:waiting`
to running (nil), and `finish` from running or `:waiting` to
`:converged`, `:stalled`, `:refused`, `:failed` or `:stopped`. Keeping
the attribute's name keeps `status`, `log` and every `%{outcome: x}`
call unchanged. When the move is not allowed, the change records
`transition_refused`, with the loop, the from and to states and the
action, and adds an error to the changeset, so the action returns
`{:error, %Ash.Error.Invalid{}}` naming the move and writes nothing
else. Callers use `Ash.update`, not `Ash.update!`, and log the error;
this is how `lagrange_engine`'s `cancellation.ex` classifies a refused
cancel. `live` filters a nil outcome, or `:waiting` with a task run that
waits or runs (D1). `gc.ex` keeps reading nil as running.
Alternative: write `running` and migrate old rows. Rejected: it blinds
every loop on older code that shares the database until its pin moves.

### D5. Migration and old duplicates

One migration; it creates `loop_leases` and writes no row and no
`outcome` (D4). The keys of loops started before it are taken by the
watch (SCR-006): each tick, right after the settle pass of D1,
`LoopMove.adopt/1` takes one lease per change of each loop live by
`coding-loop/FR-293` (no outcome, or `waiting` with a task run that
waits or runs) that holds none, newest first, through the `take` action,
epoch 1; a loop one of whose changes is already held takes no key: its
takes run in one transaction, which a refused take rolls back (SCR-009). A running
loop's lease expires `stale_after` from the tick, a waiting loop's has none.
A backfill in the migration would be an `INSERT ... SELECT` that
`migrations.check` withholds as unclassifiable
(`Lagrange.PlatformMigrationClassifier`), and it would run inside the
deploy's window.

The settle pass runs before the adoption, so the waiting loops with no
open run are finished before keys are taken, and none of them holds a
change for ever.

The watch's orphan pass also takes live loops that hold no lease of
their own. For each, it:
1. stops its unit through `ServiceUnit`;
2. keeps each running run's worktree diff under its run's ref, with the
   same call a park uses (`coding-loop/FR-033`);
3. finishes the loop `failed`;
4. puts an inbox item naming the holder.

### D6. Renewal and the lapse sweep

The runner starts a process linked to it (`Lagrange.Loop.Lease.Keeper`)
that renews the loop's leases every 30 seconds with one bulk update
filtered on `loop_id` and `epoch`, as `StageLease.renew/2` does; zero
rows renewed means the loop was reaped, and the keeper exits, which
takes the runner down. `park` clears `expires_at` in the same
transaction; `resume` sets a new holder, raises `epoch` and sets
`expires_at`. The watch's orphan pass (`Watch.orphans/3`) becomes the
lapse sweep: it reads leases with `expires_at < now()` and the loops
whose owner is not alive, and reaps each by the steps of
`coding-loop/FR-301`: it stops the unit and finishes the loop `failed`
with an `orphaned` event naming the holder, the last renewal and the
reason `lease lapsed`, then gives the leases back. It keeps and faults
no run itself (SCR-003): `Lagrange.Loop.Reap` (`coding-loop/FR-381`)
parks a no-ask run only when its loop has an `orphaned` event, keeping
its worktree under the run's ref, and the watch answers that orphan ask
once. A run faulted first would be `failed`, which no answer resumes.
The event kind `reaped` stays the run event of `coding-loop/FR-381`. This is the heartbeat
`queue-answers-for-the-supervised-loop` first put on `Loop` as
`beat_at`; one row now carries ownership and liveness, as the engine's
stage lease does.

### D7. Fencing by epoch

The runner holds `{loop, epoch}` for its process
(`Lagrange.Loop.Store.Fence.hold/2`), beside its keeper. Every store
write of that process (the `Loop` `finish` and `park`, `TaskRun` creates
and updates, `Event` creates) checks, under row locks in the action's
transaction, the loop's row first, that the loop still holds every key
of its changes at that epoch (SCR-008). An epoch counts the tenures of
one loop's key: a take starts it at 1 and a resume raises it, so it
tells a resumed loop's earlier process from its current one, while the
loop id tells a reaped loop from the next holder. A fenced write changes
nothing and fails with an `Ash.Error.Invalid` the runner's
`Ash.update!` raises, so the runner stops; once the transaction is gone,
a `fenced` event names the loop, its epoch, and the loop and epoch the
check found holding the key. A branch move already compares the old head (`git update-ref
<ref> <new> <old>`), so a reaped runner's late commit fails there too.
This is the fencing token of Kleppmann's lease analysis: a lease alone
cannot stop a paused holder that wakes after expiry. Alternative: rely
on the unit stop. Rejected: a stopped unit's process can outlive the
stop by seconds, which is the window a late write lands in.

### D8. Backoff from the loop rows

The check applies only to a change handed back by `resume --change`
(`coding-loop/FR-609`, a `handed_back` event on its newest failed loop)
(SCR-004): the restart after a failed unit of `coding-loop/FR-273/S1`
and `coding-loop/FR-015/S4` happens in the same tick, and the platform
crash restart of `coding-loop/FR-325` has its own backoff. For a
handed-back change, the watch's start check reads the change's loops
newest first, counts the leading `failed` ones (n), and skips the
change while
`now < finished_at + min(10 s * 2^(n-1), 300 s)`. `finished_at` is a new
attribute of `Loop` that `finish` sets; the migration sets it to
`inserted_at` on old finished rows. No new table: the
loop rows already hold every input. `status` prints the same deadline.
`Runner.start/7` from `mix lagrange.loop run` does not check it and
prints the deadline it skipped. Alternative: a per-change counter
column. Rejected: a second copy of what the rows say.

### D9. Two ticks at once

`coding-loop/FR-293/S3` runs two `Watch.tick/2` calls at once in
`live_loop_test.exs`, each with its own worktrees directory, on the
shared sandbox connection (SCR-007). The `duplicate_tick` fault kind of
`Lagrange.Loop.Test.World.schedule/2` (`coding-loop/FR-307`) is left to
`simulate-the-loop-with-a-fake-agent`, which builds the world.

## Reuse record

- AshStateMachine: not used for `Loop`; it needs a non-nil state (D4).
  The move table follows `TaskRun`'s transitions.
- `Lagrange.Loop.Reap` and its orphan ask (`coding-loop/FR-381`):
  adopted for a lapsed loop's runs (D6).
- `Ash.Resource` identity: adopted as the unique key, no custom SQL check.
- `Watch.orphans/3`: extended into the lapse sweep and the duplicate stop.
- The runner's keep-under-ref call: adopted for a reaped loop's diff.
- `Lagrange.Loop.Test.World` (`coding-loop/FR-307`): not used; it is not
  built yet (SCR-007).
- `lagrange_engine`'s one-active-run index, stage lease, lapse sweep and
  refused-cancel error: patterns copied, files cited in Context. The
  code is not shared: the engine's tables are tenant-scoped and the
  loop's are a machine's bookkeeping.

## Risks / Trade-offs

- [A change shared by two lines of changes cannot start while either
  runs or waits] -> intended; the second waits for the next tick.
- [A parked loop holds its change for days] -> intended, as in the
  engine; `status` lists it with its ask, and an answer or a withdraw
  frees it.
- [A slow store delays a renewal past `stale_after`] -> 300 seconds is
  ten missed renewals; the reap keeps every diff.
- [The duplicate stop kills a loop a person watches] -> its diff is kept
  and the inbox says why.
- [Backoff hides a change that fails at once] -> `status` shows it, and
  the spend breaker of `bound-every-loop-spend` still holds it.

## Migration Plan

Deploy runs the migration; the first tick adopts the keys of live loops,
newest first, and stops the older duplicates. Rollback:
drop `loop_leases`. No `outcome` is rewritten, so the previous code and a
loop on an older pin read every row as before.
