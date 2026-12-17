## Context

See proposal.md, Why and Evidence. The code paths today:

- `Lagrange.Loop.Watch.room/1` is the limit less `in_flight/2`, the
  active `lagrange-loop-*` units less the slot waiters
  (`coding-loop/FR-588`). Once `coding-loop/FR-552` lands, every run unit
  of the host counts. Neither looks at what a unit is doing.
- `Lagrange.Loop.TurnSlots` already bounds the coder turns running at
  once (`coding-loop/FR-012`, `coding-loop/FR-140`). A loop takes a turn
  slot only for the turn itself (`Runner.account_turn/3`).
- After a turn, `Runner.checked/7` runs `preformat/3` and `run_check/2` in
  the slot. `Gate.check/4` routes a `precommit` to a seat
  (`coding-loop/FR-723`) and, for a remote seat, runs `mix
  gatehouse.remote precommit --seat NAME` attached. The loop holds its
  unit, its slot and its BEAM until the remote run ends.
- The task commit is made after a green check, by `Runner.close/6`.
  Before that, the turn's tree is uncommitted in the slot.
  `Worktree.keep/2` writes it under the run's kept ref
  `refs/loop/<run8>/<task>`, as a park does.
- A resume of a parked run is `Runner.answer/4`: it restores a slot
  (`restore_worktree/5`, `coding-loop/FR-375`, `coding-loop/FR-587`) and
  resumes the coder session by `run.session_id`.

## Goals / Non-Goals

**Goals:** a loop that only waits for a remote verdict holds no unit, no
slot and no place in the turns limit; the verdict brings it back on a warm
slot; a short local gate keeps the slot it would otherwise rebuild; the
share of loop wall time with an agent turn running is measured.

**Non-Goals:** see proposal.md.

## Decisions

### D1. Phases, and two bounds instead of one

The runner records the loop's phase on the loop row (`Loop.phase`, with
`phase_at`) at each change:

- `boot` from the loop's start until its first turn takes a turn slot,
  and while a woken loop takes and prepares its slot;
- `turn` while a coder turn holds a turn slot, from the session start to
  the turn's end;
- `gate` from `preformat/3` to the check's verdict;
- `wait` while it waits for a slot (`coding-loop/FR-586`), for a turn slot
  past its first, for a limit hold, or for anything else.

The watch reads the phases of the live loops of every repository of the
loop database (the same read as `Limits.holders/1`). The turns limit
counts the units in `boot` or `turn`, and any unit
(`coding-loop/FR-552`) with no live loop row, which may be in a turn. The
units in `gate` or `wait` count against `loop: [gate_waits:]`, default
the turns limit. A new loop starts only when both have room, the memory
bound of `coding-loop/FR-321` has room for every live unit, and the pool
has a free slot (`coding-loop/FR-588`).

Why `boot` counts as a turn: a booting loop is on its way to a turn. If it
did not count, the watch would start more loops than it has turn places,
and they would only queue on the turn slots.

Why a second bound, not "count turn phases only": a local gate is a full
test run, and a booting loop compiles. Both cost CPU and memory, and the
load of 56 on 16 cores came from them. With no bound on them, a watch that
counted turns only would fill the host with gates. `coding-loop/FR-523`
and `coding-loop/FR-618` still hold new turns at the load bound and the
seat's ceiling. `gate_waits` bounds the units, not the load.

Alternative: one limit over every unit, as `coding-loop/FR-552` has it.
Rejected: that is what left 8 of 15 places without an agent.

Phases of the 15 units of the Evidence: `boot` 2, `turn` 7, `gate` 3,
`wait` 3. Under D1 with `turns` 12, the turns limit has room for 3 more,
and the 3 remote gates park (D2), returning their slots.

### D2. When a gate parks, and when it keeps the slot

The check decides after the route (`coding-loop/FR-723`, design D2 there),
before it runs anything:

1. The route chose a remote seat: the gate runs detached and the loop
   parks.
2. The route chose the local seat, and its predicted finish (the local
   seat's `mix precommit` duration) is at or under `loop:
   [park_gate_after_s:]` (default 300 s), or no duration is known: the
   gate runs locally and attached, and the loop keeps its slot.
3. The route chose the local seat, its predicted finish is over the bound,
   and some remote seat answered under its own ceiling: the gate goes
   detached to that seat (the earliest predicted finish among them), and
   the loop parks. The route line says `park`.
4. As 3, with no remote seat under its ceiling: as 2.

`GATEHOUSE_LOCAL_ONLY=1`, a `verify_host` or a gate other than
`precommit` never parks.

Warm-slot cost, MEASURED 2026-11-21 23:27 MSK on dev1 (proposal,
Evidence): a park costs the wake one slot take. On a slot with the same
build key that is a median 47.9 s (90th percentile 182.0 s) in Lagrange
and 35.2 s (82.8 s) in RESHER. From a seed it is 446.1 s and 212.2 s. Cold
it is 1340.6 s and 604.9 s. The default bound 300 s is over the 90th
percentile of a warm take in both products. At or under it, the gate's wait
is shorter than what a re-take could cost, so the slot stays. The Lagrange
median local precommit (161 s) keeps its slot. The RESHER median (3205 s)
parks whenever a remote seat answers.

Why a remote gate always parks: once the bundle is sent, the worktree is
not read again. The only cost of the park is the wake's slot take and a
unit boot, against a turn place and a slot held for the whole remote run.

Alternative: keep the unit alive, sleeping on `attach ID`, and return
only the slot. Rejected: the unit still holds a BEAM and a place in
`coding-loop/FR-552`'s count, and a host restart kills the sleeper. The
detached run survives both.

### D3. What the park records

After the detached start returns the run's id (`testing/FR-1446`), the
loop:

1. keeps the slot's tree under the run's kept ref (`Worktree.keep/2`,
   as `park/5` does);
2. updates the task run with `gate_park`: state `gating`, `gate_run` the
   id, `gate_seat` the seat, `gate_tree` the tree it sent, `gate_host` the
   loop host's name (`HostProfile` name), `ref` the kept ref, and
   `session_id` the coder session;
3. records a `gate_parked` event with the same fields and the predicted
   finish;
4. returns its slot (`Gc.return_slot/3`, `coding-loop/FR-587`), records
   `slot_returned`, ends with the outcome `gating`, and its unit exits 0.

`gating` is not `waiting`: no inbox item opens, `coding-loop/FR-363` does
not count it as a parked ask, and `coding-loop/FR-505`'s expiry does not
apply. A loop of the same change does not start while a run of the change
is `gating`.

### D4. The wake

Each tick, the watch reads the `gating` runs of its repository whose
`gate_host` is this host. For each, it asks the seat for the run's status
in its own VM, through `Gatehouse.HeavyRun.Remote.follow/3` with `status
ID` (`deployment/FR-483`): one ssh call, with the report's 20 s bound, and
no `File.cd!/2`. It does not start a Mix task for this. When the status is
`exit N` or `lost`, or the run is unknown to the seat, the change becomes
ready with a wake, ranked before every other ready change, and the watch
starts `mix lagrange.loop wake RUN` as a loop unit. The unit counts as any
other (D1).

`Runner.wake/3`:

1. Takes a slot, waiting as `coding-loop/FR-586` states, in this order:
   the slot path the loop last held, if it is free; else a free slot whose
   `<n>.key` equals `Warm.key_of_commit/3` of the kept ref; else any free
   slot. It switches the slot to the run's branch and puts the kept tree
   back, as `coding-loop/FR-587` does for an answer.
2. Runs `mix gatehouse.remote attach ID` as a subprocess with `cd:` the
   slot, writing the gate log as `Gate.check/4` does for an attached
   remote run (`coding-loop/FR-723`, design D1 and D3 there). The attach
   copies the log from its start and exits with the run's status, and it
   records the verdict once (`testing/FR-1446`). The output is parsed by
   `Gate.parse/2`, and one `gate_run` event is recorded (`coding-loop/FR-265`).
3. Green: the run moves `wake` to `running`, and the check is the
   recorded one (`check_reused`). The task closes by `Runner.close/6`
   with its tick and commit. The loop goes on to the next task of its
   line in the same slot, as after any green check.
4. Red: the run moves `wake` to `running`, and the coder session
   `session_id` resumes with the findings as the next turn's input, as
   `coding-loop/FR-003` and `coding-loop/FR-004` do after a local red.

The CLI keeps a session's transcript under its account's project
directory, named from the working directory. When the slot's path is not
the one the session last ran in, the wake copies the transcript into the
directory of the new path, under the same account, before `--resume`.
The resume uses the session's recorded account, waiting for it as an
answer does.

### D5. Failure cases

- **Verdict lost.** The status is `lost`, or the seat does not know the
  id (its run directory is removed after 7 days, `deployment/FR-483`), or
  the status still reads `running` past the run's wall bound
  (`deployment/FR-448`) plus `loop: [gate_status_grace_s:]` (default
  600 s). The watch wakes the run with the reason `lost`, and the woken
  loop runs the gate again from the kept tree. That rerun may park again
  by D2. A second loss on the same `gate_tree` runs the gate locally and
  attached, with the slot kept, and records `gate_lost` twice. An
  unreachable seat is not a loss until the bound passes; `status` lists
  the run as `gating on SEAT, unreachable since T`.
- **Slot restored on a different host.** The kept ref, the slot pool and
  the session transcript are on the loop host that parked. Only a watch
  whose host name equals `gate_host` wakes the run. A watch of the same
  repository on another host lists it as `gating on HOST` and starts no
  loop of its change. If that host's watch does not run for
  `loop: [parked_ttl_days:]` (`coding-loop/FR-505`), the run is withdrawn
  by the same rule as a parked run, its branch and kept ref kept. Since the
  attach of the other host never ran, nothing is recorded on the tree, and
  a later loop on another host gates the tree again.
- **Session expired.** The resume fails: the transcript is missing, the
  account is gone, or the CLI refuses the id. The wake then starts a fresh
  session through the fresh-prompt path `Runner.turn_attempt/4` already
  takes after a harness fault, with the task, the kept diff's paths and the
  findings. It records `session_lost` with the reason. The task's attempt
  count goes on from the run's, so `coding-loop/FR-004`'s ladder is not
  reset.
- **The watch is down when the verdict comes.** Nothing is lost: the run
  stays `gating`, and the seat keeps the run directory for 7 days. The
  next watch tick wakes it.
- **The kept ref is gone** (a person removed it): the wake fails closed,
  the run moves `fault` to `failed` with the reason, and an inbox item
  goes to the orchestrator.

### D6. The turn share

For each loop unit's span (from `loop_started` or `wake_started` to
`loop_ended`, `stopped` or `crashed`, as recorded events), the turn time is
the sum of the `wall_ms` of its `turn` events. The share is the turn time
over the span time, summed over the spans that ended in each day. Time
between a `gating` loop's end and its wake is no span. `mix lagrange.loop
metrics` prints `turn share` per day and over the window, with the target
`>= 80 %`, and `--json` gives it as `turn_share`. The share of the
Evidence was read with this rule.

## Reuse record

Candidates looked at and taken:

- `Lagrange.Loop.TurnSlots`: bounds the turns themselves; kept as is. D1
  bounds the units around them.
- `Lagrange.Loop.Limits.holders/1`: the read across repositories, reused
  for the phases.
- `Gatehouse.HeavyRun.Remote.follow/3` and `start/4`, and `mix
  gatehouse.remote` with `--detach`, `attach` and `status`
  (`testing/FR-1446`): the detached run, the status read and the verdict.
- `Lagrange.Loop.Gate.Route.choose/2` (`coding-loop/FR-723`): the route
  and the predicted finish.
- `Worktree.keep/2`, `Gc.return_slot/3`, `Slot.wait/3`,
  `Runner.restore_worktree/5`: the park and the slot of a resume.
- `Warm.key_of_commit/3` and the slots' `<n>.key` files: the same build
  key first.
- `Runner.reused/3` and `check_reused`: a green wake commits on the
  recorded verdict.
- `Lagrange.Loop.Prepared`: the measured cost of a slot take.

Candidates rejected: `Gatehouse.HeavyRun.Queue` tickets as the record of a
parked gate, because a loop gate is not a heavy run and its verdict
belongs to the task run; `Lagrange.Loop.Inbox` items, because no person
acts on a gate wait.

## Enforcement

- The phase bound is enforced by the watch's room (`Watch.room/1`), and
  the turns by `TurnSlots`.
- The `gating` state and its transitions are enforced by
  `ash_state_machine` on `TaskRun`. No other path writes `gate_run`.
- The park and the wake are graded by the scenarios of `coding-loop/FR-725`
  to `coding-loop/FR-727`. The share is graded by `coding-loop/FR-728`.

## Risks

- A woken loop that finds no warm slot of its key pays a seed or cold
  preparation (446 s or 1341 s in Lagrange). The bound of D2 makes that
  rare for local gates, but not for remote ones. The `prepared` events of
  wakes are labelled `wake` so the cost can be read and the bound changed.
- The status read is one ssh call per `gating` run per tick. With 10
  parked gates and a 30 s tick, that is 20 calls a minute to one seat.
  The read is skipped for a run whose predicted finish is more than one
  tick away.
- Copying a transcript depends on where the CLI keeps it. If it moves, the
  resume fails and the fresh-session path of D5 applies. The task still
  ends, at the cost of the session's context.

## Compatibility review, 2026-12-17

The default `Lagrange.Loop.TaskGate` worker owns the snapshots of task commits while the next turn runs (coding-loop/FR-2026 and FR-2069). Stopping that runner before each commit would prevent the overlap and end its worker. Phase accounting and turn-share metrics work independently. Before implementing D2 to D5, settle which waits can release the runner and who retains the job and session across a restart. A phase of `gate` alone is no proof of a resumable job.
