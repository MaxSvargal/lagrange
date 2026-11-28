## Why

On 2026-11-19 an Axonn `mix prepush` on the owner's Mac waited 2h20m, and
on its second run 30 min, at 0.4% CPU, with no child process, until a
person killed it (design.md, Evidence). The step `affected_platform` had
failed at load 33.69 over the ceiling 21, and the overload rerun
(`testing/FR-1349`) ran it again on the local seat through
`System.cmd("mix", ["gatehouse.step", name, "--all"], ...)`
(`packages/gatehouse/lib/gatehouse/gates/overload.ex:399`). That child
exited, but a process it had started kept the port's output pipe open. An
Erlang port reports `exit_status` only after its output reaches end of
file, so `System.cmd` waited for a pipe nobody would close. No wait on that
path has a bound:

- the rerun's local run is a bare `System.cmd` (`overload.ex:277`), and its
  remote run streams through `Gatehouse.HeavyRun.Remote.listen/5`, a
  `receive` with no `after` (`packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:656`);
  the offload stream of a precommit has the same loop
  (`packages/gatehouse/priv/mix/gate_slot.exs:1188`);
- the gate itself waits on its running steps in a `receive` with no
  `after` (`packages/gatehouse/lib/gatehouse/gates.ex:210`), and prints
  nothing while it waits, so a hang and a long step look the same;
- `packages/gatehouse/lib` starts children at 191 places through
  `System.cmd`, `Port.open` or `Mix.shell().cmd`, and `ops/lib` at 40; only
  the queue runner (`testing/FR-1356`), the mutation runner and the remote
  report (`heavy_run/remote.ex:350`) bound theirs, and only the queue runner's guard
  puts the child in a process group of its own.

The queue's hang watch (`testing/FR-1356`) does not reach this case: a bare
`mix prepush` holds its seat in its own process through
`Gatehouse.HeavyRun.hold/3` (`gatehouse/gates.ex:943`), with no runner beside it, which
that change names as a non-goal.

Two more faults of the same Axonn prepush (design.md, Evidence): at load
28 Axonn's `mutants.check`, run inside `openspec.check`, could not write the
relative `openspec/unrecorded-faults.ceiling` although the file was there,
because the VM's working directory, one per VM, was not the root while
steps ran beside it; gatehouse itself moves it in `Remote.run/2`
(`heavy_run/remote.ex:317` to `:319`), and Mix moves it for each umbrella child of a
task it runs recursively. The overload rerun of that step then passed, yet
its dependents stayed `skipped` and the prepush ended red with "0 failed, 6
skipped": a step's dependents are settled as blocked while the run goes on
(`gatehouse/gates.ex:239`), the rerun happens only after every step ended
(`Overload.apply/4` at `gatehouse/gates.ex:1134`), and nothing runs the blocked
dependents again.

## What Changes

- **Every child a gate starts is bounded and reaped** (`testing/FR-1397`).
  One runner starts each child command of `packages/gatehouse/lib` and of the
  gate steps in `ops/lib`: in a process group of its own, ended when it has
  printed nothing and used no CPU for `heavy_run: [hang_minutes:]` (30 by
  default, the setting `testing/FR-1356` reads) or past a deadline its
  caller gives. When the child exits, or a bound ends it, the whole group is
  ended and the output pipe closed, so the caller gets the exit status
  within a 10-second grace whatever a process the child started still holds.
  A hung child ends with exit 124 and the line `hung: printed nothing and
  used no CPU for N minutes: COMMAND in DIR`. A source rule refuses a new
  bare `System.cmd`, `Port.open` of a command or `Mix.shell().cmd` in those
  directories.
- **The overload rerun and the remote streams end a hang** (`testing/FR-1398`).
  The overload rerun's local and remote runs, the remote seat's stream and
  the precommit offload's stream end at the same quiet bound; the step is
  then failed with both runs' text and the hung line naming the seat and the
  command, and the gate goes on to its verdict instead of waiting.
- **A waiting gate prints a heartbeat** (`testing/FR-1399`). A gate that has
  printed nothing for 60 s while steps run, or while the overload rerun
  waits for a seat or runs, prints one line naming the gate's time so far
  and each running step with its time and the age of its last output.

- **Gate code never moves the VM's working directory** (`testing/FR-1400`).
  `Remote.run/2` passes the root to its commands instead of `File.cd!`; a
  step whose Mix task Mix would recurse over umbrella children in the gate's
  VM runs as a child process; the gate checks the working directory as each
  step lands, sets it back and fails the step that moved it, naming the
  directory; the source rule of `testing/FR-1397` also refuses `File.cd`,
  `File.cd!` and `:file.set_cwd`.
- **A green overload rerun lets its dependents run** (`testing/FR-1401`).
  After the reruns, each step a now-green rerun blocked, with no other red
  blocker, runs on the same tree, and its result replaces the block.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1397` to `testing/FR-1401` (added).
  `testing/FR-1398` bounds the waits `testing/FR-1349` and
  `testing/FR-1347` (in `route-heavy-runs-to-the-seat-that-finishes-first`)
  introduced, and `testing/FR-1401` completes the green rerun of
  `testing/FR-1349`; `testing/FR-1397` reuses the quiet test and the setting of
  `testing/FR-1356` (in `stop-only-your-own-heavy-run-and-end-a-hung-one`).

## Non-Goals

- **A machine-wide FIFO for heavy runs across checkouts.** It exists and is
  being finished elsewhere. Heavy runs on one machine already take one seat,
  the loopback port 47047 that neither Axonn's nor Lagrange's
  `.gatehouse.exs` moves (`testing/FR-935`), in arrival order
  (`testing/FR-1277`, `packages/gatehouse/lib/gatehouse/heavy_run/arrival.ex`).
  What let load reach 23 to 33 over a ceiling of 21 is the work that takes
  no seat: a bare `hold/3` admits without the load check queue tickets get
  (`testing/FR-1348`), and precommits and agents' `mix test` runs take no
  heavy seat. The approved `admit-every-gate-run-through-one-seat` makes
  every gate run wait in one arrival-ordered queue admitted by CPU and memory
  capacity (`gates/FR-056`, `gates/FR-057`) and `mix prepush` an enqueue
  plus wait (`gates/FR-059`), so the queue's hang watch then covers a
  prepush too. This change does not add a second queue.
- `gatehouse.lane.*`, the loop's gate (`Lagrange.Loop.Gate`) and other
  packages' children: they are not gate steps. The canary's waits are
  `stop-a-hung-canary-product-at-its-deadline` (`gates/FR-025`); that
  change can take this runner for its group wrapper.
- A total deadline for every child. The quiet bound is the default; a
  caller that knows its time passes a deadline. A child that spins at full
  CPU forever is a different fault, bounded today only by the queue
  ticket's timeout (`testing/FR-1240`).
- Scheduler flags of gate and test VMs (`bound-the-schedulers-of-gate-and-test-vms`)
  and dependency waits between changes (`wait-less-on-dependency-chains`):
  neither bounds a process wait.

- Axonn's `mutants.check` reads and writes a path relative to the working
  directory (apps/axonn/dev/mix_tasks/mutants.check.ex, lines 53, 260
  and 299). That is Axonn's code; with `testing/FR-1400` the directory stays
  the root, and making the path absolute is an Axonn follow-up.

## Metric

- Hours a gate waited on a child that had exited or was idle: 2h50m on
  2026-11-19 over two runs; target at most `hang_minutes` plus 10 s per
  hang. Falsified by a gate log whose heartbeat shows a step with no output
  for longer than `hang_minutes` and no hung line after it.
- Prepush runs that end red with no failed step after a green overload
  rerun: 1 on 2026-11-19; target 0, falsified by a summary line with
  `0 failed` and a non-zero exit (`testing/FR-1401/S1`).
- Bare child spawns in `packages/gatehouse/lib` and `ops/lib`: 231 today,
  0 when the change lands, held there by the source rule.

## Impact

- gatehouse: a new `Gatehouse.Child` (the runner), `priv/heavy_guard.pl`
  (relays the child's output and ends its group when it exits),
  `Gatehouse.HeavyRun.Queue.Runner` (its port loop moves onto the runner),
  `Gatehouse.Gates.Overload` (`run/3`, `pick/2`), `Gatehouse.HeavyRun.Remote`
  (`lane_gate/4`, `stream/4`, `listen/5`), `Gatehouse.Gates` (the step wait
  and the heartbeat), `Gatehouse.Mutation.Runner.mix_test/6`, every other
  child spawn under `packages/gatehouse/lib`, and `priv/mix/gate_slot.exs`'s
  offload stream, which loads before compile and gets its own bound.
- ops: the child spawns of `ops/lib` and the source rule in
  `Ops.Gates.SourceRules.Core`.
- docs: `docs/agents/testing-runs.md` (what a hung line and a heartbeat
  mean); `packages/gatehouse/CHANGELOG.md`.

## Consumers

- Axonn: `.gatehouse.exs` runs `mix prepush` with `heavy: [seat: "mac"]` and
  its overload rerun on the owner's Mac, where both hangs of 2026-11-19 ran.
  Cost: each child of a gate starts under the guard (one `perl` process);
  a gate prints a heartbeat line in each quiet minute.
  Escape hatch: `heavy_run: [hang_minutes: 0]` in `.gatehouse.exs` turns the
  quiet bound off, as it does for the queue; the group reaping on exit stays.
- Reelsberry: `.gatehouse.exs` declares a `prepush` gate, which takes the
  same heavy seat and overload rerun on the same Mac.
  Cost: as Axonn's.
  Escape hatch: as Axonn's.
