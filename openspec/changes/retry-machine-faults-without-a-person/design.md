## Context

`Lagrange.Loop.MachineParks` (`coding-loop/FR-795`) already reads one head per change held only by machine parks; `Lagrange.Loop.Inbox.withdraw_askless/3` withdraws a quiet askless run; `Claims.tend/2` refreshes a stopped loop's claim with no locks (`coding-loop/FR-10008`); the steward's policy matches stream rows by field, and the ask row carries its `shape`.

## Decisions

### D1. Backoff in the watch, not the steward

The backoff path sits beside the moved-base path in `MachineParks.machine/5`: the steward gets the first window, the watch retries after it. Tries count by task over the `skipped` events of both retry reasons, so a backoff retry and a base retry share one bound.

### D2. One item per cause through `Inbox.sync/3`

The spent heads group by the park's `class`, `cause` or `environment`, else the run's kind; `Inbox.sync("machine:", ...)` keeps exactly those items and closes the rest, and each spent run's fold item closes.

### D3. Orphans by the loop's end, not by quiet time

An ended loop writes no ask; the 30-minute grace leaves `askless_after` its own case and keeps a just-ended loop's run alone.

### D4. Released locks are already the watch's

`Watch.claimed/4` releases the watch's claim on every change no live loop runs unless its loop was stopped (`coding-loop/FR-10008` keeps that one with no locks); a start claims with locks. The requirement records it and its test guards it; no code changes.

### D5. Delegation is ledger data

A `delegate` ledger entry is written by `mix lagrange.loop ledger add delegate SHAPE TEXT` after `ledger repeats` names the shape; the steward reads the open ones each pass as `answer` entries, so no policy file edit is needed; it acts in a repository the policy file names.

### D6. A hold is read again by its evidence's paths

The hold's time is its verdict event's; `git log -1 -- mix.lock PATHS` on the base names the first moved path. The run is withdrawn, not lifted in place: its coder reads the evidence again.

## Risks / Trade-offs

- A `mix.lock` bump lifts every change hold once; each coder re-holds at the cost of one short turn.
