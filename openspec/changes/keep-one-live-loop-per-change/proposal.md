## Why

`mix lagrange.loop status` shows two or three live loops for one change.
Nothing in the store forbids it: the watch reads the live loops, decides,
then writes a new `Lagrange.Loop.Store.Loop` row, so two ticks, a watch
and a person's `run`, or a restart between read and write each start a
second loop. A loop parked on an ask counts as finished, so the next
tick starts a fresh loop of the same change. Each one spends a coder
session on the same tasks and races the other on the change's branch.
A loop's `outcome` is a nil-able atom any caller may overwrite, so a
crash handler can finish a loop the orphan check already finished, and
no one sees it. A loop whose process hangs with a live process id is
never reaped, and one that is reaped can still write when it wakes. A
change that fails at once is restarted on every tick.

## What Changes

- **One live loop per change, held by the database** (`coding-loop/FR-293`):
  - a new `Lagrange.Loop.Store.Lease` row per change of a live loop, with
    a unique key on repository and change;
  - a loop parked `waiting` keeps its lease, as an engine run parked on
    input keeps its thread;
  - the `Loop` `start` action takes the keys in its own transaction, and
    a terminal outcome gives them back;
  - a refused start records no loop: the watch records `start_refused`
    and goes on, and `run` exits non-zero naming the holder and its ask.
- **Old duplicates are stopped, never lost**: after the migration, the
  watch stops each live loop that holds no key, keeps its runs' diffs
  under their refs, and finishes it `failed` with an item naming the
  holder.
- **A loop is a state machine** (`coding-loop/FR-294`): `Loop` uses
  AshStateMachine, as `TaskRun` does, over `outcome`. A disallowed move
  records `transition_refused` and returns an error the caller handles.
- **A lease proves the loop lives** (`coding-loop/FR-301`): holder,
  epoch, renewal every 30 seconds and expiry after 300; the watch reaps
  a running loop whose lease lapsed, as the engine's lapsed-stage sweep
  does. This is the heartbeat `queue-answers-for-the-supervised-loop`
  first planned on `Loop`.
- **Fencing**: every runner write carries its epoch, and a reaped
  runner's late write is refused with `{:error, :fenced}`.
- **Backoff** (`coding-loop/FR-302`): after `failed` loops in a row, the
  watch waits 10 s, 20 s, 40 s and so on, up to 5 minutes, before the
  next; a person's `run` does not wait.
- `Runner`'s refusal records through a new `refused` create action, which
  takes no key.
- The suite of `coding-loop/FR-307` gets the duplicate-tick scenario and
  the `duplicate_tick` fault kind.

## Non-Goals

- Answer delivery and turn timeouts
  (`queue-answers-for-the-supervised-loop`).
- A state machine for `Hold` or `Item`.
- Changing which changes the watch picks.
- Running the loop on `lagrange_engine`; this change copies its patterns.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-293`, `coding-loop/FR-294`,
  `coding-loop/FR-301` and `coding-loop/FR-302`.

## Impact

- `lagrange_loop`:
  - store: `store/loop.ex` (state machine, `finished_at`, `park`,
    `resume`), new `store/lease.ex`, `store.ex`, and one migration (the
    keys of live loops oldest first, `ON CONFLICT DO NOTHING`; `outcome`
    null to `running`, then not null; `finished_at`);
  - a new `lease/keeper.ex` linked to the runner;
  - readers of a nil `outcome`: `store/loop.ex` `live`, `gc.ex`, `log.ex`;
  - writers: `watch.ex` (launch, the lapse sweep in `orphans`, crashed,
    the duplicate stop, the backoff check) and `runner.ex` (`start/7`,
    `refuse/5`, and the epoch on its store writes);
  - `status.ex`: the backoff deadline;
  - tests: new `live_loop_test.exs`, `lease_test.exs` and
    `backoff_test.exs`; `simulation_test.exs` gains
    `coding-loop/FR-293/S3`; `test/support/world.ex` gains
    `duplicate_tick`.

## Consumers

- `packages/lagrange_loop/lib/lagrange/loop/watch.ex`, run by the Lagrange server loop: a duplicate tick starts nothing, and a hung loop is reaped.
  Cost: one lease row per live loop and one renewal write per 30 seconds.
  Escape hatch: `give_back` frees a lease a dead loop holds; the lapse sweep does it on its own.
- The RESHER loop.
  Cost: one migration.
  Escape hatch: as above.
