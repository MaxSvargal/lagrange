## Context

Read on `main` (ebcf892d): `NotifyParent.change/3` runs `Events.after_commit(fn -> Signals.child_finished(run) end)` and returns the result unchanged. `Signals.deliver/3` answers `{:error, {:run_finished, state}}` under the run's lock. `Media.finish/2` calls `signal(ended)` and discards it. `Lagrange.Engine.Test` drains `@queues [:stages, :run_reconcile, :experiments]` plus the queues of `jobs_left(run_id)`. `Upgrade.call_sites/2` uses `uniq: true` over `{path, line}`.

## Decisions

### D1. One function reads a platform signal's answer

`Lagrange.Engine.Flow.Signals.sent/3` takes the sender's name, the run id and the answer, logs `:run_finished` at debug and any other error at warning, emits `[:lagrange, :engine, :signal, :refused]` with `%{sender, run_id, reason}`, and returns `:ok`. `NotifyParent` and `Media.signal/1` call it. Alternative: log inside `deliver/3`. Rejected: a caller of `Lagrange.Engine.signal/4` wants the error as a value (`engine/FR-572`), and logging there would log a product's own handled refusals.

### D2. The seam sits after the write

The new scenario reuses `engine/FR-572`'s seam (Ash's read stop event) but arms it on the first read after the signal's transaction commits, completing the run there. The right implementation answers `:ok`; the re-read variant answers `:run_finished`. Together with FR-572/S1 this pins the decision to the lock.

### D3. The drive follows the run's signals

After a drive sees the run reach a terminal state, it drains jobs whose args name the run in a signal's `run_id`, in any queue, with recursion, then reports them in the drive's result. `listeners: false` skips with a log line. Alternative: add `:effects` to `@queues`. Rejected: it would run every other test's effects in this test's process.

### D4. The count is in the notice

`call_sites/2` returns `{path, line, count}`; a notice for a line with two calls reads `<file>:<line> calls ... (2 calls on this line): <answer>`. One notice per line stays, as `platform/FR-141` D5 chose.

## Enforcement

Tests per scenario; `engine/FR-594` also by a fault test that makes `deliver/3` answer an unexpected error.

## Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Flow.Signals.deliver/3` and its lock | Reused; unchanged. |
| `Events.after_commit/1` | Reused; the callback now calls `sent/3`. |
| `[:ash, domain, :read, :stop]` seam of `engine/FR-572` | Reused for D2. |
| `Lagrange.Engine.Test` drain and `jobs_left/1` | Extended with the signal filter. |
| `Upgrade.call_sites/2`, `notice_calls/3`, `rename_call/4` | Reused; one more field. |
| `:telemetry.execute/3` | Reused; no new reporter. |

## Risks / Trade-offs

- [Product tests start failing when their listeners run] → That is the defect surfacing; `listeners: false` is the explicit escape and it logs.
- [Debug logs hide a frequent `:run_finished`] → It is normal; telemetry carries only the abnormal ones.

## Migration Plan

Lagrange first; products take it through the pin. Rollback is a revert.

## Open Questions

None.
