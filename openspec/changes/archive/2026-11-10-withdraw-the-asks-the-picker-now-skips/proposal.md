## Why

Seven runs of `converge-a-loop-host-in-one-command` (tasks 6.1, 6.2, 7.1,
8.1, 9.1, 9.2 and 10.1) sit as asks in `mix lagrange.loop inbox`. The loop
started them before the picker learned to skip attended tasks and tasks
waiting on an unlanded change (`coding-loop/FR-235`). The picker would
skip each of them now, yet their asks stay until a person answers them,
and there is no command to withdraw one. Each costs a person a turn that
decides nothing.

## What Changes

- **Stale asks are withdrawn (`coding-loop/FR-248`).** At each watch tick
  and on `status` and `inbox`, a waiting run whose open task the picker
  now skips ends with the ask `withdrawn: REASON` and a `skipped` event
  with the reason. It leaves the inbox; `status` lists it under
  "Skipped:"; `inbox` prints a `withdrawn` line when it withdraws one.
- The task stays open, so the next loop of its change picks it once the
  reason clears, as `coding-loop/FR-235` already does.

## Non-Goals

- A withdraw or cancel command: the automatic check needs no person.
- Restarting a change whose loop has already run: the watch starts each
  approved change once, and a person or the orchestrator reruns it with
  `run CHANGE --from LOOP`, as for any change that ended `waiting`.
- A new run state: the run takes the existing `:fault` transition from
  `waiting` to `failed`, and its ask says why.

## Risks and decided questions

- Risk: `status` shows a withdrawn run as `failed`. The ask beside it
  reads `withdrawn: ...`, and the loop's own outcome stays `waiting`, so
  `gc` keeps its worktree and the run's kept diff stays under its ref.
- Risk: a person who meant to answer a withdrawn ask finds the run no
  longer waiting; `answer` says so, and the task runs again in the next
  loop of its change once the reason clears.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-248`.

## Impact

- `packages/lagrange_loop`: `Inbox` (`withdraw/2`), `Tasks`
  (`skip_reason/2` made public), `Watch` (`tick/2`) and
  `Mix.Tasks.Lagrange.Loop` (`status`, `inbox`), in the app
  lagrange_loop.
