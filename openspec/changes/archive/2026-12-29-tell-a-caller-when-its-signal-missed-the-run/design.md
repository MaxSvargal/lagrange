## Context

The facade `Port.AgentRuns` (`engine/FR-547`) promises that a run
already over refuses a signal with `:run_finished`. It keeps that
promise only when the run ended before the facade's own read. The
engine already decides under the run's lock and knows the answer
(`{:ok, :over}`), but it folds that answer into `:ok`.

## Decisions

### D1. One decision, under the lock

`Flow.Signals.deliver/3` returns `{:error, {:run_finished, state}}` for
a run it finds terminal under the lock, in place of `{:ok, :over}`. The
facade's own pre-check stays as a fast path that saves a transaction,
but no longer decides alone. `Refused.from/1` maps the engine's answer
to `reason: :run_finished` with the state as detail. Callers of
`Lagrange.Engine.signal/4` that ignore the result are unaffected. A
caller that matched `:ok` for an over run now gets the truth, as
`engine/FR-547` already says.

Alternatives: drop the pre-check (rejected: it saves a transaction on
the common case); lock the run in the facade (rejected: the engine owns
the run's lock, and the facade would hold it across a second call).

### D2. A retargeted call is a notice per call site

`Upgrade.rename_call/3` already walks every call. It adds one Igniter
notice per rewritten call, through `Igniter.add_notice/2` as
`notice_pin_shadows/1` does. The notice names file, line and the
refusals of the new function. The refusals are given by the upgrade
step, not parsed from the target's docs, so the step that retargets the
call states what changed.

### D3. A workaround carries the test that ends it

A characterization test runs Igniter's `rename_function` after an
include-all on a fixture and asserts that nothing was renamed. When an
Igniter upgrade fixes it, the test fails with the message "Igniter
renames after include-all now: drop `Upgrade.rename_call/3` and use
`Igniter.Code.Module.rename_function`". Reporting upstream is a
person's act (outward-facing), so it is an attended task.

### D4. The seam is Ash's own read event

The race test needs no hook in the engine. Ash ends every read with
`[:ash, <domain>, :read, :stop]`; the test arms a one-shot handler in
its own process that completes the run on the first read of a `Run`
after arming, which is the facade's read. The engine's lock comes
after it, so the race is placed, not timed. The oracle's variant of
re-reading the run after the engine call also answers `:run_finished`
in this window; its own defect, a false refusal for a signal written
just before the run ended, lies after the lock and is outside
`engine/FR-572`'s scenarios. The test injected the code on `main`
instead.

`Signals.child_finished/1` and the media job's signal ignore the
answer, so a parent or run already over still takes nothing quietly.

### D5. Both fixtures, two files and one file

`platform/FR-141/S1` names two files with one call each; task 2.1's
oracle puts both calls in one file. The test keeps the scenario as
written and adds a second case with two calls in one file, so a notice
per file fails one of them. `rename_call/4` takes the answers as an
optional fourth argument and reuses `call_sites/2` of `notice_calls/3`;
the notice reads `<file>:<line> now calls <new>/<arity> in place of
<old>/<arity>: <answers>`. Two calls on one line share one notice,
since the notice names the line.

## Reuse record

- `Lagrange.Engine.Flow.Signals.deliver/3` and its lock (`locked/1`).
- `Lagrange.Engine.Port.AgentRuns.Refused.from/1` and `running/1`.
- `Igniter.add_notice/2`, as used by `Upgrade.notice_pin_shadows/1`.
- `Igniter.Code.Function.function_call?/3`, already used by
  `rename_call/3`.
- `Lagrange.Engine.RunView.terminal_states/0`.

## Enforcement

- The race test drives a run to `:completed` between the facade's read
  and the engine's lock through a test seam, so the race is not left
  to timing (`engine/FR-572/S1`).
- The notice test runs the upgrade on a fixture product with two call
  sites (`platform/FR-141/S1`).
- The characterization test of D3 fails on the Igniter version that
  makes the workaround obsolete.

## Risks / Trade-offs

- **A caller that pattern-matched `:ok` from the engine on an over
  run.** It now sees an error, which is the defect being fixed. The
  upgrade notice names each call site.

## Open Questions

None.
