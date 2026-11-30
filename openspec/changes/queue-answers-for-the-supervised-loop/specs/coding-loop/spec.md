## ADDED Requirements

### Requirement: `coding-loop/FR-295` - an answer is queued, and the watch delivers it

`mix lagrange.loop answer RUN TEXT` SHALL only store the answer on the
waiting run, move the run to `answered`, print that the answer is queued
and exit 0; it SHALL start no coder turn and SHALL change no worktree,
branch or session. At each tick the watch SHALL resume the loop of each
`answered` run in a supervised unit, taking the loop's lease with a new
holder and epoch (`coding-loop/FR-301`), and that unit SHALL deliver the
answer: move the run to `running` and resume its session with the
answer, as `coding-loop/FR-005` describes. A second answer to an
`answered` run SHALL replace the queued one. A delivery that ends in a
harness fault (`coding-loop/FR-250`) SHALL put the run back to
`answered` and its loop back to `waiting`, with its answer, kept diff,
session and branch as they were, and the watch SHALL NOT deliver it
again before 10 seconds times 2 to the power of the number of faults
minus 1 have passed; after three such faults in a row the run SHALL go
back to `waiting` with its answer kept, and an inbox item SHALL name
the fault. `status` SHALL show an `answered` run with the age of its
answer.

#### Scenario: answer returns at once {#coding-loop/FR-295/S1}
- **GIVEN** run R waiting on an ask
- **WHEN** a person runs `mix lagrange.loop answer R "use the lot id"`
- **THEN** the command exits 0 printing that the answer is queued, R is `answered` with that text, no coder turn ran, and R's branch head is unchanged

#### Scenario: the watch delivers the queued answer {#coding-loop/FR-295/S2}
- **GIVEN** run R `answered` and its loop `waiting` on R's change
- **WHEN** the watch ticks
- **THEN** one unit starts for R's loop, R's coder resumes its own session with the answer in its input, and R is no longer `answered`

#### Scenario: three faults hand it back {#coding-loop/FR-295/S3}
- **GIVEN** run R `answered` and an agent CLI found nowhere on `PATH`
- **WHEN** the watch ticks four times, each after the delivery's wait
- **THEN** R is `answered` after the first two delivery faults, `waiting` with its answer kept after the third, one inbox item names the fault, and R's branch head never moved

### Requirement: `coding-loop/FR-296` - a turn has a silence limit and a lifetime, and a reaped answer is delivered again

Every agent turn the loop starts SHALL end when the agent has written
no output for `loop: [turn_silence:]` (default 300 seconds), or when it
has run for `loop: [turn_lifetime:]` (default 3600 seconds) since it
started, whichever comes first; when both are reached at once, the
silence SHALL be named. The loop SHALL stop the agent's process and end
the turn as a harness fault (`coding-loop/FR-250`) whose reason names
the limit and its seconds. A turn that carried a queued answer SHALL
put its run back to `answered` by the fault rule of
`coding-loop/FR-295`; any other run SHALL be faulted with that reason
and its worktree diff kept under its ref.
When the watch reaps a loop (`coding-loop/FR-301`), the reap pass of
`coding-loop/FR-381` SHALL put each run of it that was delivering an
answer back to `answered`, once per answer, with its diff kept under
its ref, instead of parking or faulting it. When a runner resumes a session, for an
answer or a reaped run's retry, the session's peak and the run's spent
tokens SHALL start from the values its last `turn` event recorded,
never from 0.

#### Scenario: an answer killed mid-turn is delivered again {#coding-loop/FR-296/S1}
- **GIVEN** the simulation world of `coding-loop/FR-307`, run R `answered`, and the `kill_unit` fault scheduled during the coder's turn that carries R's answer
- **WHEN** the watch ticks past `stale_after`
- **THEN** the loop is finished `failed` with an `orphaned` event naming `lease lapsed`, R's diff is under its ref, R is `answered` again, the next tick delivers it once, C has at most one live loop after every tick, and the tokens stay under the scenario's bound

#### Scenario: a silent turn is stopped {#coding-loop/FR-296/S2}
- **GIVEN** a coder turn whose agent writes one event and then nothing, with `turn_silence: 2`
- **WHEN** 2 seconds pass
- **THEN** the agent's process is stopped, the turn returns a harness fault naming `turn_silence` and 2 seconds, no agent exit status is recorded, and the run is faulted with its diff under its ref

#### Scenario: a resumed session keeps its spend {#coding-loop/FR-296/S3}
- **GIVEN** run R whose last `turn` event recorded a session peak of 120000 and 300000 tokens spent
- **WHEN** R's session resumes with an answer and its first call holds 125000 tokens
- **THEN** R's session peak is 125000 and its spent tokens are 300000 plus that call's

#### Scenario: a busy turn ends at its lifetime {#coding-loop/FR-296/S4}
- **GIVEN** a coder turn whose agent writes an event every half second, with `turn_silence: 2` and `turn_lifetime: 3`
- **WHEN** 3 seconds pass
- **THEN** the agent's process is stopped and the turn returns a harness fault naming `turn_lifetime` and 3 seconds

### Requirement: `coding-loop/FR-303` - `run` and `plan` queue a request, and the watch is the only dispatcher

`mix lagrange.loop run` and `mix lagrange.loop plan` SHALL record a
request naming the repository, the kind, the changes and the options,
and SHALL start no loop themselves. Only the dispatcher SHALL start
loops: the watch's tick, or, when no watch holds the repository's claim,
the command itself running one tick of the same code under that claim.
The dispatcher SHALL take queued requests oldest first, start each as
the watch starts a loop (`coding-loop/FR-293`), and record on the
request the loop it started or the refusal. A request from a person
SHALL NOT wait for a change's backoff (`coding-loop/FR-302`). The
command SHALL then follow the loop's log and exit with the loop's
outcome, or non-zero with the refusal; with `--detach` it SHALL print
the request and exit 0 at once. Stopping the command SHALL NOT stop the
loop.

#### Scenario: a run is queued and the watch starts it {#coding-loop/FR-303/S1}
- **GIVEN** a watch holding the repository's claim and no live loop on change C
- **WHEN** a person runs `mix lagrange.loop run C --detach`
- **THEN** the command exits 0 printing the request, no loop of C is recorded until the watch's next tick, and that tick starts one loop of C in its unit and records it on the request

#### Scenario: a run follows its loop {#coding-loop/FR-303/S2}
- **GIVEN** a watch holding the repository's claim and change C held by waiting loop A
- **WHEN** a person runs `mix lagrange.loop run C`
- **THEN** the next tick records the refusal on the request, and the command prints the refusal naming A and exits non-zero

#### Scenario: no watch, the command dispatches {#coding-loop/FR-303/S3}
- **GIVEN** no watch holding the repository's claim
- **WHEN** a person runs `mix lagrange.loop run C`
- **THEN** the command takes the claim, runs one dispatch, one loop of C starts in its unit, and the command follows it to its outcome

#### Scenario: a plan is queued the same way {#coding-loop/FR-303/S4}
- **GIVEN** a watch holding the repository's claim
- **WHEN** a person runs `mix lagrange.loop plan C --detach`
- **THEN** the command exits 0 printing the request, and the watch's next tick starts the planner's loop for C and records it on the request

### Requirement: `coding-loop/FR-297` - a lifted same-ask hold comes back when the ask does

The change hold that three or more runs waiting on the same ask place
SHALL be placed again when, after a person lifts it, another run of
that change waits on the same ask, whether or not the alert's inbox
item is still open. The alert SHALL stay one inbox item per change and
ask.

#### Scenario: the ask comes back after a lift {#coding-loop/FR-297/S1}
- **GIVEN** change C held for three runs waiting on the same ask, the hold lifted with `mix lagrange.loop resume --change C`, and the alert's inbox item still open
- **WHEN** a fourth run of C parks on the same ask and the watch ticks
- **THEN** C is held again, and the inbox still holds one item for that ask

## MODIFIED Requirements

### Requirement: `coding-loop/FR-005` — a disputed contract parks its task, not the change

When the coder, or the restart's coder, files a change request as a file
under the change's `scr/`, with its evidence (a failing compile or test,
or a measured gain), the task's run SHALL wait with an ask naming the
request's file, and the loop SHALL go on with the next open task. `mix
lagrange.loop answer RUN` SHALL decide the ask, and the loop SHALL resume
the same coder session with the answer and the request's file
(`coding-loop/FR-295`). A finish repair task that parks SHALL wait the
same way, and the answer SHALL find it from the loop's record of the
repair when the change's `tasks.md` does not hold it. The answer SHALL
find the run's task before it is queued, and a task it cannot find
SHALL leave the run waiting.

#### Scenario: a change request {#coding-loop/FR-005/S1}
- **WHEN** the coder of task 2.1 files a change request and task 2.2 is open
- **THEN** 2.1 waits on a person and 2.2's run starts

#### Scenario: the answer {#coding-loop/FR-005/S2}
- **WHEN** a person answers 2.1's ask
- **THEN** 2.1's coder resumes its own session, and the answer is in its input

#### Scenario: a blocked finish repair takes the answer {#coding-loop/FR-005/S3}
- **GIVEN** a failing finish command and a repair task `finish-1` whose coder parks it as blocked
- **WHEN** the loop ends and a person answers `finish-1`'s ask
- **THEN** its run was waiting, its coder resumes its own session with the answer, and the run converges
