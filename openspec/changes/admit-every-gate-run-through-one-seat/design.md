## Context

Grounding, on `server/main` 56e74905a:

- `./mix.exs:1-3` requires `packages/gatehouse/priv/mix/step_alias.exs`
  and `gate_slot.exs`; `:66-78` wrap `precommit`, `prepush`, the lane
  sets and `openspec.check` in `GateSlot.alias/2`.
- `gate_slot.exs` (1190 lines) defines `Gatehouse.GateSlot`,
  `GateSlot.Arrival` (`:456`, a copy of `HeavyRun.Arrival`),
  `GateSlot.Peak` (`:613`) and `GateSlot.Offload` (`:741`); `:57-70`
  offload only when the alias text is exactly `gatehouse.run precommit`;
  `:1071` runs `Code.eval_file(".gatehouse.exs")`.
- `lib/gatehouse/heavy_run.ex` (412 lines) holds port seats under
  `GATEHOUSE_HEAVY_RUNS` and host seats under `GATEHOUSE_HOST_HEAVY_RUNS`
  from port 47000; `heavy_run/` holds `queue.ex` (954), `route.ex`,
  `seat.ex` (375), `pull.ex`, `remote.ex`, `arrival.ex`, `records.ex`,
  `turns.ex` and `docker_disk.ex`.
- `lib/gatehouse/seat.ex` (259 lines) is the daily worktree prune of
  `testing/FR-1342`, unrelated to admission.
- `lagrange-prepush` (553 lines) and `lagrange-lane-gate` (194 lines)
  under `packages/lagrange_host/priv/ansible/roles/loop_host/files/` keep
  their own queue files and supersede rules (`lagrange-prepush:300-330`
  polls `$PREPUSH_LOGS/prepush-$s.queue`).
- `lib/mix/tasks/gatehouse.install.ex:35` writes plain
  `gatehouse.run <rung>` aliases, so a product gets no admission at all.

## Goals / Non-Goals

**Goals:**

- One admission path per machine: one seat, one queue, one order, one
  status command.
- Compiled, tested code for the part that runs before the compile.
- Remote targets as routing choices of that queue, not transports.

**Non-Goals:**

- Changing the router's scoring (`testing/FR-1347`) or the queue's
  records (`testing/FR-1241`).
- In-run budgets (`Gatehouse.Budget`, `Gates.Yield`).

## Decisions

### D1 - `Gatehouse.Seat` lives in a dependency-free package built as an archive

`packages/gatehouse_seat` holds `Gatehouse.Seat` (capacity, shares,
holders, waiters), the queue client and `Mix.Tasks.Gatehouse.Door`. It
has no dependencies, so `mix archive.build` makes one `.ez` that Mix
loads before any project compile. `gatehouse` lists it as a path or git
dependency for compile-time references; the preflight archive check of
`gates/FR-055` pins the archive to the dependency's exact version, so the
two copies on the code path are one build. `mise.toml` installs it with
a `postinstall` hook that runs `mix archive.install` on the pinned
build, and the `loop_host` role does the same on the host.

Alternative rejected: an escript wrapper (`gatehouse-seat run -- mix
...`), which starts a second VM per run and cannot hold the share in
the gate's own process. Alternative rejected: admit after the deps
compile, which lets cold compiles run unadmitted on a full machine,
the overload F5 started from.

Enforcement: `packages/gatehouse_seat/test` runs in the normal compile
path; `mix gatehouse.ladder --check` reports `Code.require_file` in
`mix.exs` (`gates/FR-058/S2`); the preflight refuses a version mismatch.

### D2 - One share has two dimensions, sized from measurements

A share is `{cpu, mem_mb}`. The capacity is `seat: [cpus:, memory_gb:]`,
else the machine's schedulers and total memory less a reserve. A run's
CPU weight is its rung's declared weight (heavy 1.0 of the seat's
heavy CPUs, light a fixed small part); its memory is the median of the
last three measured peaks of that rung on this machine times 1.5,
rounded up to 0.5 GiB, else `seat: [default_memory_gb:]` (6). The peak
comes from the process-tree sampler that moves from `GateSlot.Peak`
into `Gatehouse.Seat.Peak`, writing one row per run to the same ledger
the kernel's `memory_mb` metadata reads. A share is a listening
loopback port in a range the settings declare; the record beside it
names holder, run id, worktree and share, and the port alone decides.

Enforcement: `test/gatehouse/seat_test.exs` (`gates/FR-056/S1` to `S5`).

### D3 - The ticket queue is the only wait list

Every waiter, light or heavy, local or arriving from another machine,
is a ticket in `Gatehouse.HeavyRun.Queue`. `GateSlot.Arrival` and
`HeavyRun.Arrival` fold into the queue's order: arrival time, then a
starvation age (`seat: [starve_after_s:]`, default 600) after which the
oldest waiter blocks later ones. A light rung with a free light share
takes it without a ticket (`gates/FR-059/S3`) and only queues when the
light shares are full. `mix gatehouse.heavy status` reads the seat and
the queue and prints each waiter's place, share, the holders it waits on
and the dimension short.

Enforcement: `test/gatehouse/seat_queue_test.exs` (`gates/FR-057/S1` to
`S4`); a source test fails on a second `Arrival` module in any package.

### D4 - The door is one command in front of `gatehouse.run`

`mix gatehouse.door <rung>` reads the resolved settings file of
`declare-gatehouse-settings-in-one-schema` (never `.gatehouse.exs`),
takes the rung's share or enqueues and waits, and returns with the port
held by the Mix process, so the alias's next command, `gatehouse.run
<rung>`, compiles and runs inside the share. A run started inside a
held share (the env marker the door sets for its children) takes no
second share. `mix gatehouse.install` and `mix gatehouse.ladder --write`
write the two-command alias for a seated rung; `ladder --check` accepts
it as the `gates/FR-009` alias form.

Enforcement: `test/mix/tasks/gatehouse_door_test.exs` (`gates/FR-058/S1`,
`S3`) in `gatehouse_seat`.

### D5 - Offload and hand-back are targets

`seat: [targets: [:local, host: "loop"]]` lists where a run may go.
`Gatehouse.HeavyRun.Route` already scores seats by expected finish; it
now also takes light runs whose rung sets `offload: true`, and the
hand-back's heavy tiers enqueue one ticket instead of calling
`lagrange-lane-gate` over SSH. `GateSlot.Offload` goes. The host
scripts keep only argument parsing and a `mix gatehouse.heavy` call;
their queue files, supersede rules and polling loops go.

Enforcement: `test/gatehouse/heavy_run/route_targets_test.exs`
(`gates/FR-060/S1` to `S3`) and a source test in `packages/lagrange_host`
(`S4`) that fails on `sleep`, a `.queue` file or `flock` in either
script.

### D6 - Rename the prune

`Gatehouse.Seat` (the worktree prune, `testing/FR-1342`) becomes
`Gatehouse.Seat.Prune`, with `mix gatehouse.seat.install` unchanged as a
command, so `Gatehouse.Seat` names admission only.

Enforcement: the compile; the prune's existing tests move with it.

### D7 - Choices the decisions left open, as built

- The seat's ports sit at 46800 and below (a lock port, 32 share ports,
  then 2 light ports), clear of GateSlot's 47047 range and the host
  seats' 47000, so the old and new mechanisms do not collide during the
  one landing both exist. The settings may move the range (`port:`).
- A share's CPU is a quarter of the seat's CPUs for a gate run and the
  rest for a heavy run; a light run takes a light port and no capacity.
- The ledger is the file GateSlot.Peak writes (`gate-peaks` under
  `$XDG_STATE_HOME/gatehouse`), so the measurements of past runs size the
  first shares. Each row now also names its run. `GateSlot.Peak` stays
  beside the copy until task 5.1 deletes `gate_slot.exs`, since the
  aliases still run through it until then.
- A held port whose record is missing counts as a gate share of the
  default size; a record whose port is free is removed by its reader.
- One run per worktree counts gate and heavy runs, not light ones, so a
  light rung inside a worktree with a waiting prepush still runs.
- The wait list is the seat's `waiters/` directory, ordered by arrival;
  a waiter whose process is gone is removed by the next reader. Task 3.1
  makes `HeavyRun.Queue` tickets this list, so the seat's package needs no
  dependency on `gatehouse`.
- Until `declare-gatehouse-settings-in-one-schema` lands, the door reads
  the `seat` object (and its `rungs` map of rung to kind) of
  `<git common dir>/gatehouse/config.json`, else the defaults.
- The archive pin sits in the door, not in `Gatehouse.Preflight`: a
  preflight check would refuse every gate, the commit hook's precommit
  included, on a machine that has not run `mise install` yet.
- Decided by the orchestrator, process, 2026-11-24: a machine without
  the installed archive never fails a push or a gate. The door prints one
  warning naming `mise install` and the command runs unseated in-process;
  a version mismatch does the same (SCR-001).
- Decided by the orchestrator, process, 2026-11-24: task 3.1 folds
  `HeavyRun.Arrival` into the seat's order and leaves `GateSlot.Arrival`
  to task 5.1, which deletes it with `gate_slot.exs`; the `gate_slot.exs`
  copy loads before any compile, and `precommit` and `prepush` run through
  it until tasks 3.2 and 4.1. The source test that bans a second `Arrival`
  module exempts `gate_slot.exs` by path until 5.1 removes the exemption.
- Decided by the orchestrator, process, 2026-11-24: `gatehouse` depends on
  `gatehouse_seat`, which has no dependencies, so `mix gatehouse.heavy
  status` reads the seat through its records API rather than reading its
  files a second time.
- Until task 5.1 deletes the heavy-run port seats, a `HeavyRun.hold` that
  waits for its product's ports lists itself in the seat's `waiters/`
  with a `scope` naming those ports (`Gatehouse.Seat.Records.join/3`). It
  is ordered among the waiters of its scope, as `HeavyRun.Arrival`
  ordered one product's waiters, and the seat's own admission (its
  blocker and one run per worktree) passes over it, so two products'
  prepushes keep running side by side (`testing/FR-1231/S1`) and a door
  run in a worktree whose prepush waits is not refused. `mix
  gatehouse.heavy status` lists it in the one list as waiting for its
  scope. The scoped waiters go with the port seats in task 5.1.
- A heavy rung's door enqueues through `mix gatehouse.heavy -- mix
  <rung>` and ends the alias with the run's status; the queued `mix
  <rung>` runs inside the heavy run, where the door takes nothing. The
  enqueue sits in the door, not in `Gatehouse.Gates.main/2`, so its
  in-process callers and the hand-back's `mix gatehouse.run prepush
  --json` keep running locally. The door loads the dependencies' paths
  first when `gatehouse.heavy` is not loaded, so a heavy rung's enqueuer
  compiles its dependencies, as `GateSlot.alias(..., heavy: true)` does
  today; a heavy rung skips the archive check, which guards only a
  pre-compile share. A ticket a stopped waiter left stays queued for
  `heavy: [abandon_after_s:]` (300 s, `testing/FR-1410`) with no waiter.
- `gates/FR-059/S3` passed before task 3.2's code: the door of task 2.1
  already takes a light share beside a heavy holder without a ticket.
- `mix gatehouse.install` writes the door form only for a rung the
  settings seat, and no settings file seats one yet, so it writes the
  plain aliases as before. `mix gatehouse.ladder` has only `--check`
  until `give-every-repository-one-gate-ladder-and-lane-worker` adds
  `--write`.
- Lagrange's `test.affected`, `test.contracts`, `test.tiers`, `test.live`
  and `openspec.check` take the door form now. `precommit` keeps
  `GateSlot` for its offload (task 4.1) and `prepush`, `test.lanes` and
  `gatehouse.handback` keep it for the heavy queue (task 3.2). A door run
  inside a `GateSlot` or heavy-run holder takes no second share.

## Reuse record

Checked and reused: `Gatehouse.HeavyRun.Queue` (tickets, enqueue, wait,
cancel), `HeavyRun.Records` (the reboot-safe records of
`testing/FR-1241`), `HeavyRun.Route` and `HeavyRun.Seat` (load, ceiling
and finish-time routing of `testing/FR-1346` to `FR-1350`),
`HeavyRun.Remote` and `Pull` (the host transport the targets use),
`GateSlot.Peak` (moved, not rewritten), `Gatehouse.Preflight` (the
archive pin of `gates/FR-055`). Checked and not reused:
`Gatehouse.Budget` (test units inside a run, not admission),
`Gates.Yield` and `Gates.Overload` (inside an admitted run),
`HeavyRun.Turns` (container scenarios inside one run; it stays),
`Gatehouse.Seat` the prune (renamed, D6).

## Risks / Trade-offs

- [Two copies of `Gatehouse.Seat` on the code path] -> the preflight
  pins the archive to the dependency's version; a mismatch warns and the
  run goes on unseated.
- [A machine without the archive runs its gates unseated] -> the door
  prints one warning naming `mise install` and the alias goes on
  (SCR-001); the run is not admitted, so it can overload the machine.
- [Folding the host queue loses a supersede rule a lane relies on] ->
  task 4.1 lists each rule of `lagrange-prepush` and maps it to a queue
  behaviour or drops it with a reason.
- `testing/FR-935`'s archived heading carries an em dash, so its REMOVED
  block is written at archive time by the person; its content is
  `gates/FR-056` and `gates/FR-059`.

## Migration Plan

1. Ship `gatehouse_seat` and the door beside `GateSlot`; Lagrange's
   aliases switch; `GateSlot` stays unused for one landing.
2. Fold the arrival modules into the queue; delete `gate_slot.exs` and
   `step_alias.exs` and the `mix.exs` lines.
3. Move offload and hand-back onto targets; shrink the host scripts.
4. Delete `GATEHOUSE_HEAVY_RUNS`, `GATEHOUSE_HOST_HEAVY_RUNS` and
   `GATEHOUSE_GATE_SLOTS` and their seats.

## Forward review

### Related changes

- Builds on `queue-heavy-runs-and-wait-on-them-by-id` and
  `route-heavy-runs-to-the-seat-that-finishes-first`.
- Supersedes `keep-the-gate-seat-honest`,
  `admit-pre-compile-gate-waiters-in-arrival-order`, the mechanisms of
  `size-local-gate-slots-by-measured-peak` and
  `take-heavy-run-turns-across-a-hosts-products`, and the gate part of
  `share-one-capacity-ledger-across-a-hosts-loops`.
- Related, unchanged: `stop-only-your-own-heavy-run-and-end-a-hung-one`
  (its cancel and hang rules act on the same tickets).

### Options

One-way door: the archive name, the door task and the `seat:` section
are what every product's `mix.exs` and `mise.toml` name.

Criteria, in order: one wait list per machine; admission before the
compile; compiled, tested code; no daemon.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| A. Archive door plus `Gatehouse.Seat` over the existing queue (reuse `HeavyRun.Queue`) | a package, a task, the fold | one queue per machine | archive and dep version skew | ~900 removed net |
| B. Admit after the deps compile, all in `gatehouse` | delete `priv/mix` | cold compiles run unadmitted | the overload returns | ~1200 removed |
| C. A seat daemon per machine | a service and its install | one process to keep alive | a dead daemon stops every gate | ~600 added |
| Choice | A | | | |

Switch if: the archive and the dependency skew more than once a month,
measured by the preflight's mismatch count.

### Load and time budget

The door reads one settings file and binds one port: target under
200 ms on a warm machine, to be `MEASURED` in task 2.1 against the
current `GateSlot.alias` start. Status reads the records directory, under
100 ms for 50 tickets.

### Complexity

Admission is O(waiters) per freed share; today's sizes are under 10
waiters and 4 shares.

### Resource bounds

One port per holder in a declared range; one record file per ticket,
removed at done and swept at boot by `testing/FR-1241`; no daemon. A
crash leaves a record whose port is free, which the next reader treats
as gone.

### Recursion and re-entry

A gate run inside a held share (a step that runs `mix test.lanes`, a
canary product run) sees the door's marker and takes no second share; a
queued run never waits on its own ticket.

### Failure and degraded mode

A missing archive warns once naming `mise install` and the run goes on
unseated (SCR-001). A target that does not
answer is passed over and named. A corrupt record is ignored with a
warning and the port decides.

### Security and tenancy

The records hold paths and run ids, no secrets; host targets use the
SSH transport of `HeavyRun.Remote` with the host's existing keys.

### Public interface

New: `mix gatehouse.door`, the `gatehouse_seat` archive, `seat:` with
`targets:`. Changed: rung aliases gain the door. Removed:
`Gatehouse.GateSlot.alias/2`, `GATEHOUSE_HEAVY_RUNS`,
`GATEHOUSE_HOST_HEAVY_RUNS`, `GATEHOUSE_GATE_SLOTS`. `mix gatehouse.heavy`
subcommands stay.

### Observability

`mix gatehouse.heavy status` shows every holder and waiter with the
dimension short; each run's route line and its log path by run id; the
peak ledger row per run.

### Second and third step

A third machine is one more target. At 10x waiters the per-share scan
stays linear in waiters and well under a millisecond.

## Evidence

- 2026-12-04, lane lglandprio2-1204 (Lagrange 25253261e4): RESHER landing batches of up to 40 heads waited over
  1000 s behind lane precommits on the check host 178 (load 58-65 of 64 cores; "heavy run ... has waited 1003 s on the
  load"). The lane added a gate run class (`--class land|main`) to lagrange-lane-gate and to the heavy queue. The one
  seat must keep that class on every gate run: a land or main run goes ahead of every lane run for the seat, is not held
  back by the load or idle floor while lane runs fill the host, and lane runs yield to a waiting landing.
