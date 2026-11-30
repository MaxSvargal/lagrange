## ADDED Requirements

### Requirement: `coding-loop/FR-293` - a change has at most one live loop

The loop's store SHALL hold at most one live loop per change of a
repository, enforced by a unique key in the database, not by a read
before a write. A loop is live while it is `running`, or `waiting` with
a task run that waits or runs. A `waiting` loop none of whose runs waits
or runs SHALL be finished by the next watch tick with the outcome of its
last run, and gives its keys back there; so does a withdrawal of its
last waiting run. Deliveries of one loop SHALL run one at a time.
Starting a loop SHALL take
that key for each of its changes in the same transaction that records
the loop, and a loop SHALL give its keys back in the transaction that
moves it to an outcome other than `waiting`.
A start that finds a change held by a `running` loop SHALL record no
loop and SHALL return a refusal naming the change and the loop that
holds it. A start that finds a change held by a `waiting` loop SHALL
leave that change out and record it held with the reason "waits on RUN"
(`coding-loop/FR-363`), and SHALL start the rest; when no change is
left, it SHALL record no loop and SHALL return a refusal naming the
change, the waiting loop and its ask. The watch SHALL record a refusal
as a `start_refused` event and go on with its tick, and `mix lagrange.loop
run` SHALL print it and exit non-zero.
A loop that is live but holds no key (one started before this
requirement) SHALL be stopped by the next watch tick: its unit stopped,
each of its runs' worktree diffs kept under the run's ref, and the loop
finished `failed` with an item naming the loop that holds the change.
The migration SHALL only add the key table. Each watch tick, after it
settles waiting loops, SHALL take the keys of the loops live by this
rule that hold none, newest first, all the keys of a loop's changes or
none of them, and only then stop the live loops left without a key.

#### Scenario: a second start of a live change is refused {#coding-loop/FR-293/S1}
- **GIVEN** loop A `running` on change C
- **WHEN** a second loop over C and D starts
- **THEN** no second loop is recorded, the refusal names C and A, and D has no live loop

#### Scenario: two starts at once take one key {#coding-loop/FR-293/S2}
- **GIVEN** no live loop on change C
- **WHEN** two processes start a loop over C at the same moment
- **THEN** exactly one loop over C is live and the other start is refused

#### Scenario: a duplicate watch tick starts nothing twice {#coding-loop/FR-293/S3}
- **GIVEN** change C startable, and two watch ticks of one repository run at once
- **WHEN** both ticks finish
- **THEN** C has one live loop, one `start_refused` event names C, and neither tick crashed

#### Scenario: an old duplicate is stopped and keeps its work {#coding-loop/FR-293/S4}
- **GIVEN** loops A and B live on change C, A older, both started before the key existed, and A's run holding an uncommitted diff
- **WHEN** the store is migrated and the watch ticks
- **THEN** B holds C, A's unit is stopped, A's diff is under its run's ref, A is finished `failed`, and the inbox names B

#### Scenario: a parked loop keeps its change {#coding-loop/FR-293/S5}
- **GIVEN** loop A `waiting` on the ask "which lot?" for change C
- **WHEN** the watch ticks and a person runs `mix lagrange.loop run C`, a start over C alone
- **THEN** no second loop over C is recorded, the refusal names A and "which lot?", and A still holds C

#### Scenario: a waiting loop with no open run is settled {#coding-loop/FR-293/S6}
- **GIVEN** loop A `waiting` on change C whose runs all ended, the newest `converged`
- **WHEN** the watch ticks
- **THEN** A is finished `converged`, C has no key, and a start of a loop over C is not refused

#### Scenario: deliveries of one loop run one at a time {#coding-loop/FR-293/S7}
- **GIVEN** loop A `waiting` with runs R1 and R2, each holding a recorded answer, and room for two deliveries
- **WHEN** the watch ticks, and ticks again after R1's delivery ends
- **THEN** the first tick starts R1's delivery only, the later tick starts R2's, and no `fenced` event names A

### Requirement: `coding-loop/FR-294` - a loop moves through named states

A loop SHALL be in exactly one of `running`, `waiting`, `converged`,
`stalled`, `refused`, `failed` and `stopped`, and SHALL start in
`running`. It
SHALL move from `running` to `waiting` or to an outcome, from `waiting`
back to `running` when a queued answer is delivered, and from `waiting`
to an outcome. A move the store does not allow SHALL leave the loop
unchanged, SHALL record a `transition_refused` event naming the loop,
both states and the action, and SHALL return an error naming the
refused move to the caller, which handles it and SHALL NOT crash. A
running loop SHALL be stored with no outcome, and a row stored with no
outcome SHALL read as `running`, so that a loop on older code that
shares the store still reads it as live.

#### Scenario: a finished loop is not finished again {#coding-loop/FR-294/S1}
- **GIVEN** loop A finished `failed` by the watch's orphan check
- **WHEN** the crash handler finishes A `failed` again
- **THEN** A stays `failed`, the second finish returns an error naming the move from `failed` to `failed`, one `transition_refused` event names A, `failed` and `failed`, and the watch's tick goes on

#### Scenario: an old row reads as running {#coding-loop/FR-294/S2}
- **GIVEN** a loop row stored with no outcome
- **WHEN** the store reads the repository's live loops
- **THEN** the loop reads as `running` and is listed live, and its row still holds no outcome

### Requirement: `coding-loop/FR-301` - a running loop renews its lease, and a reaped loop's late writes are refused

Each lease SHALL carry its holder (host, boot id and process id), an
epoch, the time it was last renewed and the time it expires. Taking a
lease SHALL set a new holder at epoch 1, and resuming a `waiting` loop
SHALL set a new holder and raise the epoch by one. While a loop is `running`, a process linked to its
runner SHALL renew its leases every 30 seconds, moving their expiry to
`loop: [stale_after:]` (default 300 seconds) ahead. A `waiting` loop's
leases SHALL have no expiry. At each tick the watch SHALL reap each
`running` loop whose lease expired or whose owner is not alive,
whichever comes first. Reaping SHALL:
- stop the loop's unit;
- finish the loop `failed` with an `orphaned` event naming the holder,
  the last renewal and the reason `lease lapsed`, and keep and fault no
  run itself: the pass of `coding-loop/FR-381` then keeps each running
  run's worktree diff under its ref and parks it on the orphan ask the
  watch answers once, and faults only a run it cannot park;
- give the loop's leases back.

Every write a runner makes to its loop, its runs or its leases SHALL
carry the epoch the runner took. A write by a loop that no longer holds
every key of its changes, or holds one at another epoch, SHALL change
nothing, SHALL record a `fenced` event naming the loop, its epoch, and
the loop and epoch that hold the key, and SHALL fail the write; the
runner SHALL stop on it without further writes.

#### Scenario: a renewed lease is not reaped {#coding-loop/FR-301/S1}
- **GIVEN** loop A running for 900 seconds, its lease renewed 20 seconds ago
- **WHEN** the watch ticks
- **THEN** A is still running and holds its change

#### Scenario: a lapsed lease is reaped while its process id lives {#coding-loop/FR-301/S2}
- **GIVEN** a running loop whose owner's process id is alive and whose lease expired 100 seconds ago, with a run holding an uncommitted diff
- **WHEN** the watch ticks
- **THEN** the loop is finished `failed` with an `orphaned` event naming its holder, last renewal and `lease lapsed`, the run is `waiting` on the orphan ask with its diff under its ref, and the change has no lease

#### Scenario: a reaped loop's late write is refused {#coding-loop/FR-301/S3}
- **GIVEN** loop A reaped from change C, loop B holding C at epoch 1, and A's runner still running with epoch 1
- **WHEN** A's runner moves its run to `converged`
- **THEN** the write fails as fenced, the run and B are unchanged, one `fenced` event names A at epoch 1 and B at epoch 1, and A's runner exits

#### Scenario: a parked loop does not lapse {#coding-loop/FR-301/S4}
- **GIVEN** loop A `waiting` on change C for two days, its runner gone
- **WHEN** the watch ticks
- **THEN** A is `waiting`, still holds C, and no `orphaned` event names it

### Requirement: `coding-loop/FR-302` - a change that keeps failing waits longer before its next loop

After a loop of a change finishes `failed` and the change is handed back
(`coding-loop/FR-609`), the watch SHALL NOT start another loop of that
change before 10 seconds times 2 to the power of n minus 1 have passed
since that finish, where n is the number of the change's loops in a row,
newest first, that finished `failed`; the wait SHALL be capped at 5
minutes. The restarts of `coding-loop/FR-273` and `coding-loop/FR-325`
keep their own pace. A loop of the change that finishes any
other way SHALL end the row. `status` SHALL show a backing-off change
with the time its next loop may start. A person's `mix lagrange.loop
run` SHALL NOT wait: it SHALL start the loop and print the backoff it
skipped.

#### Scenario: the wait doubles with each failure {#coding-loop/FR-302/S1}
- **GIVEN** change C whose last three loops finished `failed`, the newest 30 seconds ago, and is handed back
- **WHEN** the watch ticks, and ticks again 11 seconds later
- **THEN** the first tick starts no loop of C and `status` shows C backing off for 10 more seconds, and the second tick starts one

#### Scenario: the wait is capped at five minutes {#coding-loop/FR-302/S2}
- **GIVEN** change C whose last ten loops finished `failed`, the newest 301 seconds ago, and is handed back
- **WHEN** the watch ticks
- **THEN** a loop of C starts

#### Scenario: a person's run does not wait {#coding-loop/FR-302/S3}
- **GIVEN** change C backing off for 200 more seconds
- **WHEN** a person runs `mix lagrange.loop run C`
- **THEN** a loop of C starts and the command prints the backoff it skipped
