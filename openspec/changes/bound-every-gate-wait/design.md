## Context

See proposal.md, Why. The code paths as they stand at `016a3c9a7`:

- `Gatehouse.Gates.Overload.rerun/3` (`packages/gatehouse/lib/gatehouse/gates/overload.ex:108`)
  picks a seat (`pick/2`, `:191`, polling every 15 s up to
  `GATEHOUSE_OVERLOAD_WAIT_MS`, so that wait is bounded) and then runs
  the step: `run(:local, ...)` (`:235`) is `System.cmd("mix",
  ["gatehouse.step", name, "--all"], ...)` (`:237`) with no bound; a remote
  seat goes through `Remote.run/2` (`:253`).
- `Gatehouse.HeavyRun.Remote.stream/4` (`packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:227`)
  opens `sh -c 'exec ssh ...'` and `listen/5` (`:238`) receives lines and
  `exit_status` with no `after`. The `ssh` options are `BatchMode` and
  `ConnectTimeout` only (`:19`), so a dead connection is not noticed.
  The short asks (`lane_gate/4`, `:112`) do have a deadline (`collect/3`,
  `:140`), but on it they `kill -9` the `sh` pid only and leave the port
  open. `Gatehouse.GateSlot.Offload.listen/4`
  (`packages/gatehouse/priv/mix/gate_slot.exs:1005`) is the same unbounded
  loop for a precommit offload.
- `Gatehouse.Gates` waits on its step tasks in a `receive` with no `after`
  (`packages/gatehouse/lib/gatehouse/gates.ex:204`). The gate prints when a
  step lands; nothing between. The heavy seat's waiter prints a line every
  60 s (`packages/gatehouse/lib/gatehouse/heavy_run.ex:337`) and the test
  lanes print a progress line (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:467`).
- The queue runner (`packages/gatehouse/lib/gatehouse/heavy_run/queue/runner.ex:112`)
  starts a ticket's command under `priv/heavy_guard.pl`, which puts it in a
  process group of its own and records a signal's sender; its hang watch
  (`Gatehouse.HeavyRun.Queue.Watch`, `testing/FR-1356`) calls a run hung when
  it printed nothing, its process set did not change and its CPU time rose
  by less than 1% of a span. The guard waits for its child only
  (`priv/heavy_guard.pl:121`) and waits for the group only after a signal
  (`:127`), so a process the child left in its group, or one that left the
  group, still holds the port's output after the guard exits.

### Evidence

MEASURED 2026-11-19 on the owner's Mac (14 CPUs, ceiling 14 × 1.5 = 21,
`Gatehouse.HeavyRun.Seat.ceiling/1`, `heavy_run/seat.ex:131`), Axonn `mix prepush`,
twice:

- `affected_platform` failed at load 33.69 over 21; the gate printed
  `rerunning it once` and picked the local seat.
- The BEAM then sat at 0.4% CPU for 2h20m (first run) and 30 min (second)
  until killed. `ps` showed no child process of the BEAM. An
  `erl_crash.dump` taken with SIGUSR1 showed the main process in
  `System.do_cmd/3` called from `Overload.run/3` from `Overload.rerun/3`.
- Load stayed 23 to 33 over the session while several Claude sessions ran
  gates on the same Mac.

An Erlang port opened with `:exit_status` delivers `{:exit_status, _}`
only after its output reaches end of file; `System.cmd/3` returns only on
that message. A process that inherits the child's stdout and outlives it
keeps the BEAM waiting with no CPU and no child.

MEASURED 2026-11-19, the same Axonn prepush, step `openspec.check` at
load 28: Axonn's `mutants.check`
(apps/axonn/dev/mix_tasks/mutants.check.ex in the Axonn repository,
`@ceiling_file "openspec/unrecorded-faults.ceiling"` at line 53, written
at line 260, read at line 299) failed with `could not write to file
"openspec/unrecorded-faults.ceiling": no such file or directory` while
the file existed at the umbrella root. Its overload rerun passed. The
steps that need `openspec.check` (`test_build`, `test_system`, the
`affected_*` steps) were still reported `skipped, openspec.check failed`,
and the prepush ended red with "0 failed, 6 skipped".

The working directory is one per VM. In the gate's VM, gatehouse changes
it only in `Remote.run/2` (`heavy_run/remote.ex:192` to `:194`, `File.cd!` around the
offload's tree, base and bundle); `git grep` finds no other `File.cd` or
`:file.set_cwd` in `packages/gatehouse/lib`, `packages/gatehouse_openspec/lib`
or `ops/lib`, and `ops/lib/lanes.ex:296`'s `Mix.Project.in_project` runs in
a child VM. In-VM steps run their Mix task with `Mix.Task.run/2`
(`packages/gatehouse/lib/gatehouse/steps.ex:431`); in an umbrella, Mix runs
a recursive task once per child app through `Mix.Project.in_project/4`,
which wraps it in `File.cd!`. Which of these moved it during that run is
not recorded; the requirement removes both and names any other.

The block: `settle/3` (`gatehouse/gates.ex:225`) blocks a step whose need ended
`:failed` (`:229` to `:233`), during the run. `Overload.apply/4` reruns
the overload reds only after the run returns (`gatehouse/gates.ex:1062`), and
`green_result?/1` (`gatehouse/gates.ex:1087`) counts a green rerun as passed, but the
`:blocked` results of its dependents are left as they were.

## Evidence

MEASURED 2026-11-23 on 178.172.172.255, read only (`journalctl --user`
since 2026-11-19, the `lagrange-lane-gate-*` units, paired `Started` and
`Consumed ... CPU time` lines):

| units | n | wall median | wall total | CPU total | CPU over wall |
|---|---|---|---|---|---|
| Lagrange prepush, green | 46 | 2,032 s | 146,988 s | 23,600 s | 0.16 |
| Lagrange prepush, red | 55 | 2,814 s | 190,823 s | 24,678 s | 0.13 |
| Lagrange `step:*` and other | 52 | 3,125 to 3,719 s | 209,652 s | 22,599 s | 0.09 to 0.11 |
| Lagrange precommit, green | 67 | 394 s | 35,384 s | 124,394 s | 3.52 |
| RESHER prepush | 19 | 5,527 to 5,677 s | 128,343 s | 14,961 s | 0.08 to 0.13 |

A prepush unit runs `mix deps.get && mix gatehouse.heavy -- mix prepush`
and spends most of its life waiting on the heavy queue while it holds a
lane-gate seat. Meanwhile 318 run units exited with status 75 (no free
seat). On the client side, 11 route lines of 2026-11-22 in
`/home/dev1/loops/_loop/gates/` read "all 8 lane-gate seats of lagrange are
busy", and the seat history `~/.local/state/gatehouse/seat-history.tsv` on
178 holds prepush rows of up to 12,453 s.

## Goals / Non-Goals

**Goals:** no gate wait on a child, a seat stream or a step without a
bound; the exit of a child reaches its caller whatever it left running; a
person or an outer watch can tell a long step from a hung one.

**Non-Goals:** a new queue (proposal.md, Non-Goals); bounding the children
of packages other than gatehouse and of `ops/lib` outside the gates.

## Decisions

### D1. One runner, `Gatehouse.Child`, for every child a gate starts

`Gatehouse.Child.cmd/3` takes `System.cmd/3`'s arguments and options and
returns its `{output, status}`, plus `:deadline_ms`, `:hang_ms` (default:
`heavy_run: [hang_minutes:]` of the root, else 30 min, the value
`Gatehouse.HeavyRun.Queue.hang_ms/1` reads, `heavy_run/queue.ex:119`) and
`:into`/`:on_line` for the streaming callers. `Gatehouse.Child.open/3`
returns a handle for the callers that stream (`Remote.stream/4`, the
queue runner, the mutation runner). Both run the port loop that the queue
runner has today: the deadline, `Queue.Watch` for the quiet test, the stop
path TERM then KILL through `Gatehouse.Signal.group/2`.

The queue runner's own loop moves onto it, so the quiet test and the stop
path exist once. Alternatives: a `receive ... after` at each of the three
incident sites only (rejected: 231 bare spawns stay, and the next hang is
another site); `MuonTrap.cmd/3` with `:timeout` (rejected: without cgroups,
the Mac's case, it signals the immediate child only, as
`reap-a-cancelled-runs-process-group` measured, and its port has the same
end-of-file wait); `Task.await` with a timeout around `System.cmd`
(rejected: the OS processes stay and the port stays open).

### D2. The guard owns the output, so exit does not wait for end of file

`priv/heavy_guard.pl` gains one behaviour: it starts the child with its
stdout and stderr on a pipe the guard reads and copies to its own stdout,
so the guard is the only process holding the port's output. When the child
exits, the guard reads what is left for up to 1 s, TERMs the child's group,
KILLs it 10 s on if any member is left, closes its output and exits with the
child's status. A process that left the group (`setsid`) and still writes
gets `SIGPIPE`; its output after the child's exit is lost, which is the
point. The signal record of `testing/FR-1355` is unchanged.

Considered: the guard writing the status to a file and the BEAM closing the
port when the guard pid is gone. Rejected: two channels for one fact, and
`Port.close/1` on a port whose pipe is still held is the case to avoid.

Without `perl` (none of the seats today), `Gatehouse.Child` runs the
command as itself, still under the deadline and quiet bound, and when the
OS pid is gone with no `exit_status` within 10 s it closes the port and
returns 1 with `exited; a process it started kept its output open`.

### D3. Words and exit codes the queue already uses

A hang ends 124 (the queue's `@timeout_exit`, `heavy_run/queue.ex:30`) with the
words of `Queue.quiet/1` (`heavy_run/queue.ex:390`): `hung: printed nothing and used
no CPU for N minutes`, followed by `: COMMAND in DIR`. The request said
"no output for N min"; the queue's words are kept so one grep finds every
hang.

### D4. The overload rerun and the streams

`Overload.run/3` calls `Gatehouse.Child.cmd/3` for the local seat with the
quiet bound and a deadline of the larger of 10 minutes and three times the
first run's seconds; a hung or timed-out rerun returns its status and the
hung line, and `finish/5` (`overload.ex:145`) already reports a red rerun
with both outputs. `Remote.stream/4` and `lane_gate/4` open through
`Gatehouse.Child.open/3`, so a quiet stream ends the `ssh` group;
`@ssh` gains `-o ServerAliveInterval=30 -o ServerAliveCountMax=4`, so a
dead connection ends in about two minutes instead of at the quiet bound.
`GateSlot.Offload.listen/4` loads before the project compiles and cannot
call `Gatehouse.Child`; it gets an `after` of the quiet bound and the same
`ssh` options, and on it `kill`s the `ssh` pid and closes the port.

### D5. The heartbeat

`Gatehouse.Gates`' step wait (`gatehouse/gates.ex:204`) gets `after` 60 s
(`:heartbeat_ms` override, for the test). The gate's output process
already timestamps each step's lines; on the `after` branch, when no line
went out in the last 60 s, the gate prints
`prepush: 12m30s; waiting on affected_platform 9m (last output 4m ago), apps_test 3m`.
`Overload.pick/2` and the rerun print the same shape while they wait.
Printing only when quiet keeps a busy gate's output unchanged, and the
line counts as output for an outer `Queue.Watch`, which is fine: the outer
watch then relies on the inner bound of D1 instead.

### D6. The working directory stays the root

`Remote.run/2` passes `root` to the offload's `tree`, `base` and `bundle`,
which then run `git` with `cd: root` instead of under `File.cd!`
(`priv/mix/gate_slot.exs` gains the argument). A step built by
`Steps.task/2` whose task `Mix.Task.recursive/1` says Mix recurses, in a
project with `apps_path`, runs through `Gatehouse.Child.cmd("mix", ...)`
with `cd: root` as `subprocess/2` (`gatehouse/steps.ex:423`) already does for
others. The step wait (D5) compares `File.cwd!()` with the root as each
step lands; on a difference it sets the root back with `File.cd!/1` (the
one allowed call, in `gates.ex`) and fails the step that landed with
`moved the VM's working directory to DIR`. The step that landed is the
likely mover, not a proven one; the message says so. The source rule
`bare_child` also flags `File.cd`, `File.cd!` and `:file.set_cwd`.

Considered: running every in-VM step as a child process. Rejected: it
gives up the warm VM the in-VM steps exist for. Considered: a lock that
serialises in-VM steps. Rejected: it serialises the steps that are in the
VM to run side by side.

`steps_umbrella_compile_test.exs` enters an umbrella with
`Mix.Project.in_project/3`, which moves the VM's working directory and
Mix's project stack, so it runs serial. The `sync` row of
`packages/gatehouse/test.ceiling` rises from 19 to 20, under the
`testing/FR-1336` target of 24.

### D7. Dependents of a green rerun run after it

After `Overload.apply/4`, the gate collects each `:blocked` result whose
`blocked_by` now holds only passed steps (a green rerun counts as passed,
`Overload.passed?/1`), and runs those steps through the same scheduler with
the finished results as `done`. Their dependents settle as usual, so a
chain unblocks in order. A step blocked by any red that stays red keeps
its block, `blocked_by` narrowed to the reds.

Considered: rerunning an overload red at once inside the scheduler, so
its dependents never block. Rejected: `testing/FR-1349` reruns a step
alone, after the load of the run is gone, and the scheduler is still
running other steps then.

## Reuse

- `Gatehouse.HeavyRun.Queue.Runner.execute/3` and `Queue.Watch`
  (`queue/runner.ex:112`, `queue/watch.ex:3`): adopted; their loop becomes
  `Gatehouse.Child`.
- `priv/heavy_guard.pl`: adopted and extended (D2).
- `Gatehouse.Signal.group/2` (`signal.ex:31`): adopted for every group
  signal.
- `Gatehouse.Mutation.Runner.mix_test/6` (`mutation/runner.ex:257`): its
  `set -m` wrapper and TERM-then-KILL are what D1 does; it moves onto
  `Gatehouse.Child.open/3`. `stop-a-hung-canary-product-at-its-deadline`
  planned to lift this wrapper for the canary; it can take
  `Gatehouse.Child` instead.
- `MuonTrap` (vendored): not adopted (D1).
- `Gatehouse.HeavyRun.hold/3` waiting note (`heavy_run.ex:337`): kept; the
  seat wait already prints.
- `gatehouse_lane_slots` (`tests/lanes.ex:1290`) and `Gatehouse.Ceiling`
  (`ceiling.ex:3`): checked and not relevant here. The first is one VM's
  lane pool, the second one VM's memory ceiling; neither queues across
  sessions (proposal.md, Non-Goals).

## Enforcement

`testing/FR-1397/S1` to `S4` run real `sh` children through
`Gatehouse.Child` and assert the status, the time and that `ps` shows no
member of the group. `S5` is the source rule `bare_child` in
`Ops.Gates.SourceRules.Core` (`ops/lib/gates/source_rules/core.ex`), run by
every precommit over `packages/gatehouse/lib/**/*.ex` and `ops/lib/**/*.ex`,
`lib/gatehouse/child.ex` excepted; it flags `System.cmd`, `Port.open` with
`:spawn` or `:spawn_executable`, `Mix.shell().cmd` and `:os.cmd`.
`testing/FR-1398/S1` extends `gates_overload_test.exs` with a rerun command
that leaves a grandchild; `S2` uses `heavy_route_test.exs`'s fake
`lagrange-lane-gate`. `testing/FR-1399/S1` uses the `:heartbeat_ms`
override. `testing/FR-1400/S1` and `S2` run a gate in
`gates_working_directory_test.exs` with a step that reads a relative file
in a loop beside a remote run and beside a step that calls `File.cd/1`;
`S3` is the same source rule. `testing/FR-1401` extends
`gates_overload_test.exs` with a dependent step.

## Risks / Trade-offs

- [The guard costs a `perl` start per child; the warm precommit is about
  5 s and runs many `git` commands] → task 1.4 measures the warm precommit
  before and after. Switch if it grows more than 5%: `git` commands then run
  through `Gatehouse.Child` without the guard, keeping the deadline and
  quiet bound.
- [A step that legitimately prints nothing and idles for 30 min, such as a
  wait on Docker, is ended] → the quiet test counts CPU and new processes,
  as the queue's does; `hang_minutes` raises it per repository.
- [A process the child put in the background on purpose is ended with the
  group] → that is the rule for a gate: nothing a step started outlives it.
  A step that needs a service keeps it in its own supervision, not as a
  stray child.
- [231 call sites change] → the change is mechanical (`System.cmd` to
  `Gatehouse.Child.cmd` with the same arguments); the source rule lands
  last, so a site missed fails precommit.

## Forward review

### Related changes

`route-heavy-runs-to-the-seat-that-finishes-first` (approved, the overload
rerun and the remote seats): extended, its waits bounded.
`stop-only-your-own-heavy-run-and-end-a-hung-one` (approved, all tasks
ticked): its hang watch is reused and its non-goal, a bare prepush, is the
case covered here. `admit-every-gate-run-through-one-seat` (approved): owns
the machine-wide queue; not duplicated. `stop-a-hung-canary-product-at-its-deadline`
(approved): can use the runner. `reap-a-cancelled-runs-process-group`
(draft): the same class on the sandbox wrapper, a different package; no
overlap. `exit-non-zero-when-a-waiting-gate-is-terminated` (draft): the
SIGTERM exit code; complementary. `bound-the-schedulers-of-gate-and-test-vms`
and `wait-less-on-dependency-chains`: unrelated to process waits.

### Options

Two-way door: `Gatehouse.Child` is `@moduledoc tier: :internal`, and the
guard is a private script; both can be replaced without a consumer change.
The one setting read, `heavy_run: [hang_minutes:]`, exists.

### Load and time budget

One `perl` process per child (about 5 ms to start on the Mac, to be
MEASURED in task 1.4); one relay copy of the child's output; one
`Queue.Watch` sample per child per `min(60 s, hang_ms / 6)`, a `ps` call.

### Complexity

O(children) per gate; the watch sample is O(processes in the child's tree).

### Resource bounds

Per child: one guard process, one pipe, one port. All end within the 10 s
grace of the child's exit or its bound. A BEAM killed mid-run leaves the
guard, which sees its stdout closed and ends the group on `SIGPIPE`.

### Recursion and re-entry

A gate's child is often another gate (`mix gatehouse.step`, a remote
`prepush`). The inner gate prints heartbeats, so the outer quiet bound
holds while the inner one runs; the inner bounds end an inner hang first.

### Failure and degraded mode

A hang becomes a red step with its hung line, 30 min after the last sign
of life, instead of an endless wait. Without `perl`, D2's fallback.

### Security and tenancy

n/a: the guard runs as the gate's user with the gate's environment; no new
input crosses a trust boundary.

### Public interface

None for products: `Gatehouse.Child` is internal; the setting exists.
`Gatehouse.Gates` output gains heartbeat lines.

### Observability

The hung line in the gate output and the `gate_step` event's message;
the heartbeat line; `step_overload` events as today.

### Second and third step

`admit-every-gate-run-through-one-seat` puts the rerun through the queue,
whose runner is then this runner. A product's own `mix` steps
(`Mix.shell().cmd` in a product's aliases) are outside gatehouse and stay
unbounded; a later change can offer the runner as a step kind.
