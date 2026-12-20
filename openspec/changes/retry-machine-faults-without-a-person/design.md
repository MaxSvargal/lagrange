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

## Forward review

### Related changes

- `retry-a-run-parked-on-a-machine-fault`: the park kinds and the moved-base retry this extends.
- `address-machine-causes-to-the-steward`: its machine checks would add kinds this backoff retries.
- `release-a-stopped-loops-locks-and-group-the-stall-reasons` (`coding-loop/FR-10008`): the claim release `coding-loop/FR-10467` restates.

### Options

Two-way door: a steward `retry` action for every machine park was rejected, because the watch already holds the heads and the clock.

### Load and time budget

One `verdict` event read and one `skipped` count per parked run per tick; one `git log -1` per change hold per tick.

### Complexity

Linear in the waiting runs of the repository.

### Resource bounds

Retries are bounded by `machine_retries` per task; the cause items are one per cause.

### Recursion and re-entry

None.

### Failure and degraded mode

A park with no verdict event takes the run's start as its time; a git read that fails leaves the hold as it is.

### Security and tenancy

Reads one repository's own rows and git history only.

### Public interface

Two `health:` keys, `machine_retries:` and `machine_backoff_minutes:`; the `delegate` ledger kind.

### Observability

The `machine:CAUSE` item, the withdrawal reasons, the brief's `orphans:` line.

### Second and third step

`ledger repeats` can list which shapes have a `delegate` entry; the cause item can name the check of `address-machine-causes-to-the-steward` once it lands.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/machine_parks.ex`,
`packages/lagrange_loop/lib/lagrange/loop/watch.ex`,
`packages/lagrange_loop/lib/lagrange/loop/blocked.ex`.
