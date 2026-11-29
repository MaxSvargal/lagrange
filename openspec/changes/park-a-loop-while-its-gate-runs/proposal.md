## Why

A loop that waits for its gate keeps its place in the turns limit and its
warm slot, so the next agent cannot start. The owner's idea (2026-11-21,
chat): a loop that waits for its check should give up its place and let
the next agent start, instead of idling. `Lagrange.Loop.Watch.room/1`
(`packages/lagrange_loop/lib/lagrange/loop/watch.ex:535`) counts a loop in
its gate as one in a turn. The measurements are under `## Evidence`.

## Evidence

MEASURED 2026-11-21 23:22 MSK on dev1 (130.17.17.61, 16 cores, load 56),
by the orchestrator, from `systemctl --user list-units`, the slot owner
files and the watch's decision:

- 15 `lagrange-loop-*` run units ran under a `turns` setting of 12
  (`Lagrange.Loop.Limits.turns/0`). `Lagrange.Loop.Watch.room/1`
  counts each unit the same, whatever it is doing (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:535`).
- The Lagrange slot pool `/home/dev1/loops/_loop/slots/lagrange-8671cc63`
  was full: "0 held by parked loops, 9 by running loops". The watch left 6
  ready changes waiting with "no free slot" (`coding-loop/FR-588`).
- Of the 15 loops: 5 were in a coder turn, 2 were starting a coder
  session, 3 were in the gate after a turn, 2 stood on "Waiting for lock on
  the build directory" of the shared checkout, 2 were booting (compiling
  deps) and 1 had stalled ("the turn moved no line"). So 8 of the 15 places
  held no agent.
- A loop gate may now run on `check-178` through `mix gatehouse.remote
  precommit` (`coding-loop/FR-723`,
  `packages/lagrange_loop/lib/lagrange/loop/gate.ex:201`). That command sends a
  bundle of the tree, so the worktree is not needed while a remote gate
  runs.

MEASURED 2026-11-21 23:27 MSK on dev1, read only, from the loop database
`lagrange_loop_dev1` (events of the last 3 days; record in
`docs/agents/measurements.md`):

- Loops that started and ended in the window (75 Lagrange, 24 RESHER) had
  an agent turn running for 35.8 % (Lagrange) and 27.7 % (RESHER) of their
  wall time, and a gate running for 30.1 % and 63.7 %.
- A local `precommit` gate took a median 161 s (90th percentile 1827 s,
  n 338) in Lagrange and 3205 s (8161 s, n 135) in RESHER.
- Taking a warm slot (`prepared` events, `source` `slot`) took a median
  47.9 s (90th percentile 182.0 s, n 49) in Lagrange and 35.2 s (82.8 s,
  n 35) in RESHER. From a seed it took 446.1 s and 212.2 s, and cold
  1340.6 s and 604.9 s.

## What Changes

- **The turns limit admits by agents in a turn** (`coding-loop/FR-724`).
  Each live loop records its phase: `boot`, `turn`, `gate` or `wait`. The
  watch's `turns` limit counts the run units in `boot` or `turn`, and the
  units with no loop row. Units in `gate` or `wait` count against a
  second bound, `loop: [gate_waits:]` (default the `turns` limit). Every
  live unit still counts against the memory bound of
  `coding-loop/FR-321`. The wait line names the counts of each phase.
- **A loop whose gate runs remotely, or would wait long, parks on it**
  (`coding-loop/FR-725`). A gate the route sends to a remote seat, or a
  local gate whose predicted finish is over `loop: [park_gate_after_s:]`
  (default 300 s) while a remote seat answers under its ceiling, runs
  detached (`testing/FR-1446`). The loop keeps the tree under the run's
  kept ref. It records the gate run's id, seat, tree and host on the task
  run, which moves to a new state `gating`, and keeps the coder session
  id. It returns its slot and ends its unit with the outcome `gating`. A
  local gate predicted at or under the bound keeps its slot and runs as
  today, in phase `gate`.
- **The verdict wakes the loop** (`coding-loop/FR-726`). Each tick, the
  watch asks the seat for the status of each `gating` run of its host. When
  the run has ended, the watch starts the change's loop before any other
  ready change. The woken loop takes a slot: its old slot if free, else a
  free slot with the same build key, else any free slot. A green verdict
  is reused, so the task commits from the kept tree and the loop goes on
  to the next task. A red one resumes the same coder session with the
  gate's findings, on a slot switched to the kept commit, with the
  session's transcript placed under the slot's path.
- **A lost verdict, an expired session or another host never strand the
  task** (`coding-loop/FR-727`). If the run is lost, its run directory is
  gone, or it still runs past its wall bound, the woken loop runs the gate
  again from the kept tree. After a second loss on the same tree, it runs
  the gate locally with its slot. A session that does not resume becomes a
  fresh session with the task, the kept diff's paths and the findings, and
  a `session_lost` event. A `gating` run of another host is listed, not
  woken.
- **The turn share is a metric** (`coding-loop/FR-728`). `mix lagrange.loop
  metrics` prints, per day, the share of loop wall time with an agent turn
  running, read from the run records, against a target of at least 80 %.

### Already covered (cited, not re-specified)

| Point | Covered by | State |
| --- | --- | --- |
| A remote gate run detached and attached by id; the verdict recorded once | `deployment/FR-482`, `deployment/FR-483`, `testing/FR-1446` in `detach-a-remote-gate-run-and-attach-by-id` | approved, 3 of 4 tasks |
| The route to the seat that finishes first | `coding-loop/FR-723` in `route-each-loop-gate-to-the-seat-that-finishes-first` | approved, 2 of 4 tasks |
| A parked loop returns its slot; a resume takes one and waits with a deadline | `coding-loop/FR-586`, `FR-587` in `free-the-slots-parked-loops-hold` | approved |
| Every run unit counts against the turns limit | `coding-loop/FR-552`, `FR-553` in `count-every-run-unit-against-the-turns-limit` | approved, 0 of 4 tasks |
| A parked run expires and is withdrawn | `coding-loop/FR-503` to `FR-506` in `end-and-repair-parked-runs` | approved |
| Loop commands of one checkout on the build lock (2 of the 15 loops) | `coding-loop/FR-509` in `end-and-repair-parked-runs` | approved |
| A coder turn holds no waiting shell | `coding-loop/FR-480`, `FR-481` in `stop-waiting-inside-a-coder-turn` | approved |
| New turns wait at the seat's load ceiling | `coding-loop/FR-618` in `admit-coders-and-agents-by-measured-load` | approved |

## Non-Goals

- The `turns` value, the pool's size and the memory default. They stay the
  host profile's and the setting's.
- Parking a prepush, a step run or a staging gate. Only a loop's task gate
  parks.
- Running a local gate detached on the loop host. A local gate needs the
  worktree, so it keeps the slot.
- The build lock of the shared checkout (`coding-loop/FR-509`) and the
  stalled turn ("the turn moved no line"), which have their own changes.
- Findings with file and line from a remote run (a non-goal of
  `route-each-loop-gate-to-the-seat-that-finishes-first`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `loop-resources`: the turns limit counts loops by phase
  (`coding-loop/FR-724`).
- `coding-loop`: the gate park, the wake, its failure cases and the turn
  share (`coding-loop/FR-725` to `coding-loop/FR-728`).

## Impact

- `packages/lagrange_loop` (app `lagrange_loop`):
  - `Lagrange.Loop.Store.Loop`: an attribute `phase` with `phase_at`, an
    action `:phase`, and the outcome `gating`.
  - `Lagrange.Loop.Store.TaskRun`: a state `gating` with transitions
    `gate_park` and `wake`, and the attributes `gate_run`, `gate_seat`,
    `gate_tree` and `gate_host`. One migration.
  - `Lagrange.Loop.Runner`: the phase records, the park after the turn, and
    the wake (`wake/3`) beside `answer/4`.
  - `Lagrange.Loop.Gate`: a detached remote run that returns its id.
  - `Lagrange.Loop.Watch`: the phase counts in the room, the status read
    of `gating` runs, and the wake start.
  - `Lagrange.Loop.Limits`: `gate_waits/1` and the phase counts.
  - `Lagrange.Loop.Status`: the `turn share` row of `metrics`.
- `packages/gatehouse`: no change. `Gatehouse.HeavyRun.Remote` serves the
  status read as it stands.
- Products: none beyond the pin bump. RESHER's loop gets the park once its
  pin includes this change.

## Metric

- Share of loop wall time with an agent turn running, from the run records:
  35.8 % (Lagrange) and 27.7 % (RESHER) over 2026-11-19 to 2026-11-21;
  target at least 80 %, printed by `mix lagrange.loop metrics`.
- Run units holding no agent while a ready change waits: 8 of 15 on
  2026-11-21 23:22 MSK; target 0 for gates that run remotely.
