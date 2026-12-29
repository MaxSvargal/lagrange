## Why

A stalled change asks a person once its stall retries are used (`coding-loop/FR-478`): the item says "Run it by hand with mix lagrange.loop run CHANGE --from RUN". When the person or the orchestrator answers that run, `mix lagrange.loop answer` refuses it: `Decide.locked/3` holds a decision only for a waiting run and otherwise ends with "run RUN does not wait on an ask: it is stalled" (`packages/lagrange_loop/lib/lagrange/loop/decide.ex:285`). The answer is lost and the restart is done by hand, outside the watch's limits and claims, with no answer in the coder's first turn. The platform can start the change again itself, so the answer should not be refused.

## Evidence

- `mix lagrange.loop answer` refuses a stalled run with "does not wait on an ask: it is stalled".
- On 2026-12-07 the orchestrator ran `mix lagrange.loop run CHANGE --from LOOP --no-wait` by hand for 10 changes.

## What Changes

- **An answer to a stalled run is recorded and queues a restart (`coding-loop/FR-2151`).** `answer RUN TEXT` and `answer --runs` record the decision of a stalled run under the item lock: on the open `stalled:CHANGE:LOOP` item of `coding-loop/FR-478` when there is one, else on a hold item with target `restart:RUN`. The command prints `restart queued` for that run and exits as for a recorded answer; in a `--runs` list a stalled run counts as recorded, not refused (`coding-loop/FR-463`).
- **The watch starts the change again from the stalled loop's branch with the answer first (`coding-loop/FR-2152`).** At its next tick with room, the watch resumes the change from the answered loop's branch, as the base-moved retry does (`coding-loop/FR-476`), under the same limits, claims and locks. The coder's first prompt carries the answer text and the stall's finding. The answered restart does not use a stall retry, and the stall count starts again after it. The decision closes when the restart starts. When the change has a newer loop, is no longer approved, or the run was ended by command (`coding-loop/FR-503`), the decision closes with that reason and nothing starts.

## Non-Goals

- Answering a failed, refused or converged run; those keep today's refusal.
- Changing the stall retry bounds or the base-moved retry.
- Starting the restart from the `answer` command itself; the watch starts it, so it waits for room like any start.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-2151` and `coding-loop/FR-2152`.

## Metric

- Stalled changes restarted by hand with `run --from`: 10 on 2026-12-07. Target 0 a day, read from `loop_started` events whose actor is a person or the orchestrator and whose `resumed` names a stalled loop.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Decide` (a stalled run in `locked/3`), `mix lagrange.loop answer` (the `restart queued` line), `Lagrange.Loop.Stalls` (an answered head and the count reset), `Lagrange.Loop.Watch` (the resume of an answered head), `Lagrange.Loop.Prompt` (the answer in the first prompt).
- No resource or migration: the hold item and the start event's data carry the new fields.
