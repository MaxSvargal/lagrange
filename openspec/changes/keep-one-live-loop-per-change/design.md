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
`finish`. `Runner.start/7` turns a lease refusal into `refuse/5` with the
error's text as the reason, so `run` prints it and exits with the
refused code.

### D3. The watch on a refusal

`Watch.launch/7` uses `Ash.create` and, on a lease error, records a
`start_refused` event with the change and holder and returns. The tick
goes on to its next change.

### D4. Loop as a state machine over `outcome`

`Loop` adds AshStateMachine with `state_attribute :outcome`, initial and
default `:running`. Transitions: `park` from `:running` to `:waiting`,
`resume` from `:waiting` to `:running`, and `finish` from `[:running,
:waiting]` to the four terminal outcomes. Keeping the attribute's name
keeps `status`, `log` and every `%{outcome: x}` call unchanged. `finish`
takes `outcome` as an argument and calls `transition_state/1`. A
wrapping change checks `AshStateMachine.possible_next_states/1` first.
When the move is not allowed, it records `transition_refused`, with the
loop, the from and to states and the action, and adds an error to the
changeset, so the action returns `{:error, %Ash.Error.Invalid{}}` naming
the move and writes nothing else. Callers use `Ash.update`, not
`Ash.update!`, and log the error; this is how
`lagrange_engine`'s `cancellation.ex` classifies a refused cancel. `live`
filters `outcome in [:running, :waiting]`. `gc.ex` reads `:running`
where it read nil.

### D5. Migration and old duplicates

One migration:
1. `UPDATE loops SET outcome = 'running' WHERE outcome IS NULL`, then
   `NOT NULL DEFAULT 'running'`.
2. Create `loop_leases`.
3. Insert one lease per (repo_root, change) of each live loop, oldest
   first, epoch 1, `ON CONFLICT DO NOTHING`; a running loop's lease
   expires `stale_after` from the migration, a waiting loop's has none.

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
`coding-loop/FR-301`, the same steps as the duplicate stop of D5 plus
the `owner died` fault. This is the heartbeat
`queue-answers-for-the-supervised-loop` first put on `Loop` as
`beat_at`; one row now carries ownership and liveness, as the engine's
stage lease does.

### D7. Fencing by epoch

The runner keeps the epoch it took. Every store write it makes (the
`Loop` and `TaskRun` transitions, events, renewals) goes through an
action with an `epoch` argument and a validation that the loop's lease
row has that epoch, checked in the action's transaction; a mismatch
records `fenced` and returns `{:error, :fenced}`, and the runner stops
on it. A branch move already compares the old head (`git update-ref
<ref> <new> <old>`), so a reaped runner's late commit fails there too.
This is the fencing token of Kleppmann's lease analysis: a lease alone
cannot stop a paused holder that wakes after expiry. Alternative: rely
on the unit stop. Rejected: a stopped unit's process can outlive the
stop by seconds, which is the window a late write lands in.

### D8. Backoff from the loop rows

The watch's start check reads the change's loops newest first, counts
the leading `failed` ones (n), and skips the change while
`now < finished_at + min(10 s * 2^(n-1), 300 s)`. `finished_at` is a new
attribute of `Loop` that `finish` sets; the migration sets it to
`inserted_at` on old finished rows. No new table: the
loop rows already hold every input. `status` prints the same deadline.
`Runner.start/7` from `mix lagrange.loop run` does not check it and
prints the deadline it skipped. Alternative: a per-change counter
column. Rejected: a second copy of what the rows say.

### D9. The simulation's fault kind

`Lagrange.Loop.Test.World.schedule/2` (`coding-loop/FR-307`) gets the
`duplicate_tick` kind: at a scheduled tick, two ticks run at once.
`coding-loop/FR-293/S3` uses it, and the seeded runs of
`coding-loop/FR-307/S5` include it from this change on.

## Reuse record

- AshStateMachine: adopted as `TaskRun` uses it, same dependency.
- `Ash.Resource` identity: adopted as the unique key, no custom SQL check.
- `Watch.orphans/3`: extended into the lapse sweep and the duplicate stop.
- The runner's keep-under-ref call: adopted for a reaped loop's diff.
- `Lagrange.Loop.Test.World` (`coding-loop/FR-307`): adopted for S3.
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

Deploy runs the migration; the first tick stops old duplicates. Rollback:
drop `loop_leases`; `outcome = 'running'` reads as live to the previous
code only after `UPDATE loops SET outcome = NULL WHERE outcome =
'running'`, which the down migration runs.
