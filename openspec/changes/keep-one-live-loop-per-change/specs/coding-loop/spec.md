## ADDED Requirements

### Requirement: `coding-loop/FR-293` - a change has at most one live loop

The loop's store SHALL hold at most one live loop per change of a
repository, enforced by a unique key in the database, not by a read
before a write. A loop is live while it is `running` or `waiting`: a
loop parked on an ask still owns its change. Starting a loop SHALL take
that key for each of its changes in the same transaction that records
the loop, and a loop SHALL give its keys back in the transaction that
moves it to an outcome other than `waiting`.
A start that finds a change already held SHALL record no loop and SHALL
return a refusal naming the change and the loop that holds it, and, when
that loop is `waiting`, its ask; the watch SHALL record that as a
`start_refused` event and go on with its tick, and `mix lagrange.loop
run` SHALL print it and exit non-zero.
A loop that is live but holds no key (one started before this
requirement) SHALL be stopped by the next watch tick: its unit stopped,
each of its runs' worktree diffs kept under the run's ref, and the loop
finished `failed` with an item naming the loop that holds the change.

#### Scenario: a second start of a live change is refused {#coding-loop/FR-293/S1}
- **GIVEN** loop A live on change C
- **WHEN** a second loop over C and D starts
- **THEN** no second loop is recorded, the refusal names C and A, and D has no live loop

#### Scenario: two starts at once take one key {#coding-loop/FR-293/S2}
- **GIVEN** no live loop on change C
- **WHEN** two processes start a loop over C at the same moment
- **THEN** exactly one loop over C is live and the other start is refused

#### Scenario: a duplicate watch tick starts nothing twice {#coding-loop/FR-293/S3}
- **GIVEN** the simulation world of `coding-loop/FR-307` with change C startable, and two watch ticks run at once
- **WHEN** both ticks finish
- **THEN** C has one live loop, one `start_refused` event names C, and neither tick crashed

#### Scenario: an old duplicate is stopped and keeps its work {#coding-loop/FR-293/S4}
- **GIVEN** loops A and B live on change C, A older, both started before the key existed, and B's run holding an uncommitted diff
- **WHEN** the store is migrated and the watch ticks
- **THEN** A holds C, B's unit is stopped, B's diff is under its run's ref, B is finished `failed`, and the inbox names A

#### Scenario: a parked loop keeps its change {#coding-loop/FR-293/S5}
- **GIVEN** loop A `waiting` on the ask "which lot?" for change C
- **WHEN** the watch ticks and a person runs `mix lagrange.loop run C`
- **THEN** no second loop over C is recorded, the refusal names A and "which lot?", and A still holds C

### Requirement: `coding-loop/FR-294` - a loop moves through named states

A loop SHALL be in exactly one of `running`, `waiting`, `converged`,
`stalled`, `refused` and `failed`, and SHALL start in `running`. It
SHALL move from `running` to `waiting` or to an outcome, from `waiting`
back to `running` when a queued answer is delivered, and from `waiting`
to an outcome. A move the store does not allow SHALL leave the loop
unchanged, SHALL record a `transition_refused` event naming the loop,
both states and the action, and SHALL return an error naming the
refused move to the caller, which handles it and SHALL NOT crash. A
loop stored with no outcome SHALL read as `running`.

#### Scenario: a finished loop is not finished again {#coding-loop/FR-294/S1}
- **GIVEN** loop A finished `failed` by the watch's orphan check
- **WHEN** the crash handler finishes A `failed` again
- **THEN** A stays `failed`, the second finish returns an error naming the move from `failed` to `failed`, one `transition_refused` event names A, `failed` and `failed`, and the watch's tick goes on

#### Scenario: an old row reads as running {#coding-loop/FR-294/S2}
- **GIVEN** a loop row stored with no outcome
- **WHEN** the store is migrated
- **THEN** the loop reads as `running` and is listed live

### Requirement: `coding-loop/FR-301` - a running loop renews its lease, and a reaped loop's late writes are refused

Each lease SHALL carry its holder (host, boot id and process id), an
epoch, the time it was last renewed and the time it expires. Taking a
lease, and resuming a `waiting` loop, SHALL set a new holder and raise
the epoch by one. While a loop is `running`, a process linked to its
runner SHALL renew its leases every 30 seconds, moving their expiry to
`loop: [stale_after:]` (default 300 seconds) ahead. A `waiting` loop's
leases SHALL have no expiry. At each tick the watch SHALL reap each
`running` loop whose lease expired or whose owner is not alive,
whichever comes first. Reaping SHALL:
- stop the loop's unit;
- keep each running run's worktree diff under the run's ref;
- fault each running run with the reason `owner died`;
- finish the loop `failed` with the event `reaped` naming the holder and
  the last renewal;
- give the loop's leases back.

Every write a runner makes to its loop, its runs or its leases SHALL
carry the epoch the runner took. A write whose epoch is not the lease's
current one SHALL change nothing, SHALL record a `fenced` event naming
the loop and both epochs, and SHALL return `{:error, :fenced}`; the
runner SHALL stop on it without further writes.

#### Scenario: a renewed lease is not reaped {#coding-loop/FR-301/S1}
- **GIVEN** loop A running for 900 seconds, its lease renewed 20 seconds ago
- **WHEN** the watch ticks
- **THEN** A is still running and holds its change

#### Scenario: a lapsed lease is reaped while its process id lives {#coding-loop/FR-301/S2}
- **GIVEN** a running loop whose owner's process id is alive and whose lease expired 100 seconds ago, with a run holding an uncommitted diff
- **WHEN** the watch ticks
- **THEN** the loop is finished `failed` with a `reaped` event naming its holder and last renewal, the run is faulted with `owner died`, its diff is under its ref, and the change has no lease

#### Scenario: a reaped loop's late write is refused {#coding-loop/FR-301/S3}
- **GIVEN** loop A reaped from change C, loop B holding C at epoch 2, and A's runner still running with epoch 1
- **WHEN** A's runner moves its run to `converged`
- **THEN** the write returns `{:error, :fenced}`, the run and B are unchanged, one `fenced` event names A with epochs 1 and 2, and A's runner exits

#### Scenario: a parked loop does not lapse {#coding-loop/FR-301/S4}
- **GIVEN** loop A `waiting` on change C for two days, its runner gone
- **WHEN** the watch ticks
- **THEN** A is `waiting`, still holds C, and no `reaped` event names it

### Requirement: `coding-loop/FR-302` - a change that keeps failing waits longer before its next loop

After a loop of a change finishes `failed`, the watch SHALL NOT start
another loop of that change before 10 seconds times 2 to the power of
n minus 1 have passed since that finish, where n is the number of the
change's loops in a row, newest first, that finished `failed`; the wait
SHALL be capped at 5 minutes. A loop of the change that finishes any
other way SHALL end the row. `status` SHALL show a backing-off change
with the time its next loop may start. A person's `mix lagrange.loop
run` SHALL NOT wait: it SHALL start the loop and print the backoff it
skipped.

#### Scenario: the wait doubles with each failure {#coding-loop/FR-302/S1}
- **GIVEN** change C whose last three loops finished `failed`, the newest 30 seconds ago
- **WHEN** the watch ticks, and ticks again 11 seconds later
- **THEN** the first tick starts no loop of C and `status` shows C backing off for 10 more seconds, and the second tick starts one

#### Scenario: the wait is capped at five minutes {#coding-loop/FR-302/S2}
- **GIVEN** change C whose last ten loops finished `failed`, the newest 301 seconds ago
- **WHEN** the watch ticks
- **THEN** a loop of C starts

#### Scenario: a person's run does not wait {#coding-loop/FR-302/S3}
- **GIVEN** change C backing off for 200 more seconds
- **WHEN** a person runs `mix lagrange.loop run C`
- **THEN** a loop of C starts and the command prints the backoff it skipped
