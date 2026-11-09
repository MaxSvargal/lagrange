## Context

`Inbox.entries/2` lists every `TaskRun` in state `waiting` as an ask.
`Tasks.pick/2` skips an attended task or one waiting on an unlanded change
with a reason (`coding-loop/FR-235`), but a run parked before that rule
keeps its ask. A parked run leaves `waiting` only through `answer`
(`:resume`) or a harness fault (`:fault`).

## Decisions

### D1. One check, `Inbox.withdraw/2`

`withdraw(root, tree)` reads the waiting runs of `root`, finds each run's
task among `Tasks.open(tree, change)`, and asks `Tasks.skip_reason/2`
(made public) for a reason. For each reason it records a `skipped` event
(`task`, `reason`, `withdrawn` run id) and moves the run through `:fault`
with the ask `withdrawn: REASON`. It returns the withdrawn runs. A run
whose task is gone, ticked or runnable is left as it is.

### D2. Three callers

`Watch.tick/2` calls it on the base's view after reading the rows, so the
server withdraws within one interval. `mix lagrange.loop inbox` calls it on
its view and prints a `withdrawn` line for each run it withdrew;
`mix lagrange.loop status` calls it on the checkout. The check is
idempotent: a withdrawn run is no longer `waiting`.

### D3. Existing state and events

The run takes the `:fault` transition (`waiting` to `failed`); no state or
action is added. The `skipped` event reuses the "Skipped:" lines of
`Status`.

## Reuse record

- `Tasks.open/2` and `Tasks.skip_reason/2` decide; `TaskRun`'s `:fault`
  ends the run; the `skipped` event and `Status`'s "Skipped:" lines show
  why.
- Candidates for a shared helper: none; one function, three callers.

## Enforcement

`coding-loop/FR-248` in
`packages/lagrange_loop/test/lagrange/loop/withdraw_test.exs`.
