## Why

On 2026-11-12 the RESHER loops for changes 08 and 173 ended `failed`
because their runs crashed with `UndefinedFunctionError
Lagrange.Loop.Git.start_point/3`: the BEAM held old modules while the
checkout held new ones during a pin move. Nothing in either change was
wrong. `Watch.guarded/5` records every exception the same way, one
`crashed` event and `outcome: :failed` (`watch.ex:938-960`), and the tick
then reads a change whose newest loop ended `failed` as finished: "its loop
... ended failed at ...; the watch does not start it again"
(`watch.ex:166-170`, through `ran/3` at `watch.ex:514-560`). Change 08
stayed `failed` until a person restarted it by hand, and about 12 changes
that depend on it waited the whole time.

Two approved changes sit next to this one and leave the gap open.
`restart-the-watch-on-new-code` makes the watch restart itself on new code,
and turns a crash of that one shape into `code_changed` only while its
identity check reports a change. `coding-loop/FR-273` retries a unit that
`systemctl` reads as `failed`, bounded by `unit_retries`. A crash that is
the platform's but is neither of those (an exception in loop code after the
BEAM already restarted, an OOM kill that ends the run before the unit
reports, a unit killed by the host) still ends the change as if its work
had failed.

## What Changes

- **A crash has a class** (`coding-loop/FR-324`). The `crashed` event and
  the loop carry `class`: `platform` when the exception is
  `UndefinedFunctionError`, `FunctionClauseError` or `:badfun` raised in a
  module of the Lagrange packages, or the run's process ended `:killed`, or
  its unit ended `oom-kill` or `signal`; `change` for every other
  exception. A `change` crash ends the loop `failed` as today.
- **A platform crash is startable again** (`coding-loop/FR-325`). The tick
  counts it as run only until the code identity of `coding-loop/FR-310`
  differs from the one the event recorded, or 10 minutes have passed,
  doubling per crash of the change up to 60 minutes. The new loop starts
  from the crashed loop's branch, as for an orphaned change. At most
  `@orphan_limit` (3) platform crashes per change.
- **Past the limit it asks once** (`coding-loop/FR-326`): one inbox item
  names the change, the count, the last error's first line and the
  `mix lagrange.loop run CHANGE --from RUN` command. `status` prints the
  class beside the outcome of each loop (`status.ex:485`).

- **An in-progress change with no live run is not silent**
  (`coding-loop/FR-346`). On 2026-11-12 a change left `in-progress` whose
  run died (an OOM kill) was never started again: the watch starts only
  `approved` changes (`watch.ex:159`), and every change depending on it
  waited with the bare reason that its dependency is open.
  `resume-a-loop-a-watch-restart-orphaned` (approved) covers an orphaned
  loop of an `approved` change only. Here an `in-progress` change whose
  every finished loop ended `orphaned` or in a platform crash, fewer than
  three, is resumed from its newest branch under the usual limits; any
  other one (no loop, a crash on merits, the limit) gets one orchestrator
  inbox item naming it, its waiting dependants and the `mix lagrange.loop
  run CHANGE --from RUN` command, and the dependants' wait lines name it.

## Non-Goals

- Deciding whether a crash is the platform's from the error text beyond the
  three exception shapes and two unit results above; any other exception
  stays a `change` crash and a person reads it.
- Restarting a loop whose change failed on merits, stalled or was refused;
  those keep `coding-loop/FR-015` and `stop-the-watch-repeating-refusals`.
- The restart of the watch itself and the `code_changed` failure of
  `restart-the-watch-on-new-code`; this change covers what that one lets
  through.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-324` to `coding-loop/FR-326` and `coding-loop/FR-346`.

## Impact

`packages/lagrange_loop`: `Lagrange.Loop.Watch` (`guarded/5` and
`crashed/2` classify; `ran/3` and the `ended` map skip a platform crash
that may restart; `exhausted/4` opens the item) and
`Lagrange.Loop.Status` (the class). The ids come from `mix
gatehouse.openspec.id_next coding-loop`.

## Consumers

- RESHER (its `mix.exs` pin of Lagrange): a pin move that crashes running loops no longer parks its changes
  and their dependents until a person notices.
  Cost: up to three restarts per change, each a new loop from the branch.
  Escape hatch: `mix lagrange.loop run CHANGE --from RUN`.
- Reelsberry, Axonn: the same through their pin.
  Cost: as for RESHER.
  Escape hatch: as for RESHER.

## Evidence

- 2026-11-12, RESHER: loops of changes 08 and 173 `failed` with
  `UndefinedFunctionError Lagrange.Loop.Git.start_point/3`; 08 blocked
  about 12 dependent changes until a restart by hand.
- `watch.ex:166-170` (the wait line), `watch.ex:938-960` (`crashed/2`),
  `watch.ex:509-560` (`@orphan_limit` and `ran/3`).
- `restart-the-watch-on-new-code` (approved): its identity check and
  `code_changed` failure; `stop-the-watch-repeating-refusals` (approved):
  refusals held by cause. Neither is edited here.
- 2026-11-12, loop host: a change left `in-progress` after its run was
  OOM-killed was not started again; its dependants waited silently
  (`watch.ex:159` filters on `approved`).
