## Context

`Runner.answer/4` resolves the parked run, the loop and the profile,
reloads `Config.load(root)`, records `answered`, resumes the run and
calls `bring_base` and `deliver` in the calling process. The mix task
calls it from the person's shell; `run` and `plan` likewise start their
loop in the person's shell, so the watch and a person are two writers.
`Watch.orphans/3` finishes live loops whose owner (a systemd unit or a
pid) is not alive, and only loops. `TaskRun` moves `running`/`waiting`
by AshStateMachine. An agent turn (`Agent.Cli.collect/5`) waits on its
port with no `after` clause: `lagrange_loop/lib` has no turn timeout, so
a hung agent holds its run until a person kills it.

After `keep-one-live-loop-per-change`, a loop holds a lease per change
while `running` or `waiting`, with a holder, an epoch and an expiry
renewed every 30 seconds, and the watch reaps a loop whose lease lapsed
(`coding-loop/FR-301`). After `split-the-runner-by-responsibility`,
delivery lives in `Lagrange.Loop.Runner.Answer` and run moves in
`Lagrange.Loop.Runner.Transition`.

## Goals / Non-Goals

**Goals:** a person's answer survives any process death between typing
it and its delivery; no turn runs past its silence limit or lifetime; a
resume never resets spend; the watch is the only process that starts
loops.

**Non-Goals:** moving the loop onto `lagrange_engine`; a job library
for the answer queue.

## Decisions

### D1. The answer queue is the run's own state; requests get one table

`TaskRun` gets `answer` (string), `deliveries` (integer, default 0),
`deliver_after` (time) and the state `answered`, with these transitions:
- `answer`: `waiting` or `answered` to `answered`;
- `deliver`: `answered` to `running`;
- `requeue`: `running` to `answered`;
- `undeliverable`: `answered` to `waiting`.

`mix lagrange.loop answer` resolves the run as today
(`coding-loop/FR-005`: it must find the task) and calls `answer`.

`run` and `plan` record a `Lagrange.Loop.Store.Request` (table
`loop_requests`): `repo_root`, `kind`, `changes`, `options`, `person`,
`state` (`queued`, `started`, `refused`), `loop_id`, `reason`.

Oban against these tables, on the merits. Oban is not a new dependency
of the repository: `lagrange_engine` depends on `oban` and `ash_oban`,
and Oban keeps its jobs in the same Postgres. It would bring
`max_attempts`, scheduled retries, pruning and telemetry. It is not
adopted here because:
- the run's state already is the answer queue, and an Oban job beside
  it is a second record that can disagree with it;
- Oban's open-source uniqueness is a check before the insert, which its
  docs say can race, so the lease of `coding-loop/FR-293` stays the real
  exclusion either way;
- Oban's queues run in a long-lived node, and the loop's only one is the
  watch, which would then run the job to launch a unit: the job is the
  tick under another name, and `run` without a watch (FR-303/S3) would
  bypass it;
- `lagrange_loop` would gain Oban's migrations and a supervisor for two
  small queues.

Revisit when the loop moves onto `lagrange_engine`, which runs Oban, or
when `TurnSlots` is next touched (its slot limit is an Oban queue limit).
Alternative: an `Item` row per answer. Rejected: a second row could
disagree with the run.

### D2. The watch is the only dispatcher

`Lagrange.Loop.Dispatch.tick/2` is the one function that starts loops,
called by `Watch.tick/2` under the `loop:<root>` claim
(`Lagrange.Loop.Claims`). Each tick it takes, oldest first:
1. queued requests, each started through `Watch.launch/7`, whose lease
   refusal (`coding-loop/FR-293`) is recorded on the request;
2. `answered` runs whose `deliver_after` has passed, each resuming its
   `waiting` loop (`resume`, a new holder and epoch, `coding-loop/FR-301`)
   in a unit through `launch/7` with `resume: %{change => run}`.

`mix lagrange.loop run` and `plan` record the request, then try the
claim: when no watch holds it, they run one `Dispatch.tick/2` and give
it back. They then follow the loop's events (`mix lagrange.loop log`'s
reader) until it finishes, or exit at once with `--detach`. The loop
runs in its unit, so stopping the command stops only the reader. In the
unit, `Runner.Answer.deliver/…` calls `deliver`, then the existing
resume, base merge and check. On a harness fault it calls `requeue`,
increments `deliveries`, sets `deliver_after` to
`now + 10 s * 2^(deliveries-1)`, and parks the loop. The dispatcher
calls `undeliverable` and puts the inbox item when `deliveries` reaches
3. A delivered turn resets `deliveries` to 0.

### D3. A turn's silence limit and lifetime

`Agent.Cli.collect/5` gets a deadline pair, as `lagrange_engine`'s
`stage_clock.ex` keeps one for a stage: silence, reset by each line the
agent writes, and a lifetime from the turn's start, never reset. Its
`receive` waits `min(silence left, lifetime left)`; on the timeout it
stops the port with the existing `stop/1` (TERM, then close) and returns
`{:error, {:turn_limit, :silence | :lifetime, seconds}}`. When both are
due in one wait, silence is named, as `stage_clock.ex` judges it first:
a turn that went quiet was not cut off by its lifetime. The runner
treats the error as a harness fault (`coding-loop/FR-250`), with the
answer rule of D2 or a run fault that keeps the diff. Defaults: 300
seconds of silence, the stall timeout Codex uses, and an hour of
lifetime, twice the longest turn the host's `turn` events show. Before
this, the lease's lapse (`coding-loop/FR-301`) caught only a dead
runner; a hung agent under a live runner was never caught.

### D4. A reaped delivery is requeued

The reap pass of `coding-loop/FR-381` (`Lagrange.Loop.Reap`) decides
each running run of a loop the lapse sweep of `coding-loop/FR-301`
reaped: it keeps the run's diff under its ref and parks it on the
orphan ask, or faults it. This change adds one rule to that pass, ahead
of both: a running run whose last event is the delivery of an answer
and whose `deliveries` is below 3 keeps its diff under its ref and gets
`requeue` instead (SCR-005). The simulation's `kill_unit` fault kind
(`Lagrange.Loop.Test.World.schedule/2`) kills a unit's process at a
scheduled tick, and the seeded runs of `coding-loop/FR-307/S5` include
it from this change on.

### D5. Spend on resume

When `Runner.Answer` or the restart resumes a session, the session map
starts with `peak` and `spent` from the run's last `turn` event, not 0.
The event already records both (`coding-loop/FR-052`, and the spend
figures of `bound-every-loop-spend`).

### D6. The same-ask hold

`Spend.same/5` places the hold when the change has no active hold and
the group has a run that parked after the last lift of the change's
hold. Today it places the hold only when `Inbox.alert` returns `:new`.
The alert keeps its key, so the inbox still holds one item.

## Reuse record

- AshStateMachine on `TaskRun`: extended with one state and four
  transitions.
- `Watch.launch/7` with `resume:`: adopted for delivery and requests.
- `Lagrange.Loop.Claims`: adopted as the single-dispatcher guard.
- `Agent.Cli.stop/1`: adopted to end a turn at its limit.
- The reap pass of `coding-loop/FR-381` (`Lagrange.Loop.Reap`): extended with the requeue.
- `Lagrange.Loop.Inbox.alert/3`: adopted for the undeliverable item.
- `lagrange_engine`'s `stage_clock.ex` (silence judged before the
  ceiling) and `flow/resume.ex` (a resume carries the run's state):
  patterns copied.
- Oban: considered, not adopted now (D1).
- Considered and not adopted:
  - `reap-a-cancelled-runs-process-group` reaps agent child processes
    inside a live run;
  - `release-room-a-dead-run-holds` frees sandbox rooms, the same
    pattern on another resource;
  - `keep-orchestration-state-in-one-store` classifies orchestrator
    state, and run state stays in this store.

## Risks / Trade-offs

- [An answer or a run waits up to one tick] -> the person sees "queued",
  and `run` follows its loop as before; a tick is a minute.
- [A quiet but working agent is stopped] -> the CLI streams an event
  per tool call and per message; five minutes without one is a hang.
  The run keeps its diff, and the limit is configurable.
- [A long turn is cut at an hour] -> the run is faulted with its diff
  kept, and the overflow split of `split-an-overflow-once-without-estimates`
  handles the work left.
- [Two `run` commands without a watch race for the claim] -> the claim
  admits one; the other's request waits for the next dispatch.

## Migration Plan

One migration adds `answer`, `deliveries`, `deliver_after` and
`loop_requests`. Runs waiting today stay `waiting`. Rollback: an
`answered` run reads as an unknown state to the previous code, so the
down migration moves `answered` runs back to `waiting`; queued requests
are dropped with an inbox item each.
