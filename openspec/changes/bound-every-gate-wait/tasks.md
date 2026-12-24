## 1. The runner

- [x] 1.1 Extend `packages/gatehouse/priv/heavy_guard.pl` to relay the child's output through its own pipe and end the child's group on the child's exit (design D2); oracle: `testing/FR-1397/S1` in `packages/gatehouse/test/gatehouse/child_test.exs` returns within 12 s and finds no group member, and fails with the relay removed
  Fault-injection: packages/gatehouse/priv/heavy_guard.pl -- the command wrote straight to the port instead of through the relay pipe
  Caught-by: packages/gatehouse/test/gatehouse/child_test.exs -- a grandchild holding the output does not delay the exit
- [x] 1.2 Add `Gatehouse.Child` (`cmd/3`, `open/3`) with the deadline, the quiet bound from `heavy_run: [hang_minutes:]`, the hung and timed-out lines and the no-`perl` fallback, and move `Gatehouse.HeavyRun.Queue.Runner.execute/3`'s port loop onto it (design D1, D3); oracle: `testing/FR-1397/S2` to `S4`, and the queue's `testing/FR-1354` to `testing/FR-1356` scenarios still pass
  Fault-injection: packages/gatehouse/lib/gatehouse/child.ex -- ended/2 returned the guard's status instead of 124 for a hung or timed-out child
  Caught-by: packages/gatehouse/test/gatehouse/child_test.exs -- a quiet child is ended with the hung line
- [x] 1.3 Move `Gatehouse.Mutation.Runner.mix_test/6` onto `Gatehouse.Child.open/3`; oracle: the mutation runner's timeout test still passes
  Fault-injection: packages/gatehouse/lib/gatehouse/mutation/runner.ex -- mix_test/6 matched ended_by: :nope so a timed-out run came back as {:exit, ...}
  Caught-by: packages/gatehouse/test/gatehouse/mutation_test.exs -- a mutant that loops forever is stopped and counted as a timeout
- [ ] 1.4 Measure the warm `mix precommit` wall time on the Mac before and after 1.1 to 1.3, five runs each, and record it in `docs/agents/measurements.md`; oracle: the recorded rows; over 5% slower takes the switch in design, Risks {tier: standard}

## 2. The incident paths

- [x] 2.1 Run the overload rerun's local seat through `Gatehouse.Child.cmd/3` with the quiet bound and the deadline of design D4; oracle: `testing/FR-1398/S1` in `packages/gatehouse/test/gatehouse/gates_overload_test.exs`
  Fault-injection: packages/gatehouse/lib/gatehouse/gates/overload.ex -- local/3 opened the child with hang_ms: 0, the quiet bound off
  Caught-by: packages/gatehouse/test/gatehouse/gates_overload_hang_test.exs -- a local rerun that leaves an idle grandchild fails with the hung line
- [x] 2.2 Open `Gatehouse.HeavyRun.Remote.stream/4` and `lane_gate/4` through `Gatehouse.Child.open/3`, add the `ServerAlive` options to `@ssh`, and give `Gatehouse.GateSlot.Offload.listen/4` the quiet bound and the same options; oracle: `testing/FR-1398/S2` in `packages/gatehouse/test/gatehouse/heavy_route_test.exs`
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/remote.ex -- lane_gate/4 returned {:ok, 0, out} for every ended child instead of its status
  Caught-by: packages/gatehouse/test/gatehouse/remote_stream_hang_test.exs -- a seat whose gate prints its seat line and then nothing ends with the hung line
- [x] 2.3 Give `Gatehouse.Gates`' step wait, `Overload.pick/2` and the rerun the heartbeat of design D5 with a `:heartbeat_ms` override; oracle: `testing/FR-1399/S1` in `packages/gatehouse/test/gatehouse/gates_heartbeat_test.exs`
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- heartbeat/2 printed on every interval whether or not the gate had printed
  Caught-by: packages/gatehouse/test/gatehouse/gates_heartbeat_test.exs -- a step that prints inside every interval gets none

## 3. The working directory and the dependents

- [x] 3.1 Pass the root into the offload's `tree`, `base` and `bundle` and drop `File.cd!` from `Gatehouse.HeavyRun.Remote.run/2` (design D6); oracle: `testing/FR-1400/S1` in `packages/gatehouse/test/gatehouse/gates_working_directory_test.exs`
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/remote.ex -- run/2 changed the VM's directory to the ticket's root and left it there
  Caught-by: packages/gatehouse/test/gatehouse/gates_working_directory_test.exs -- a remote run of another checkout leaves the working directory and a relative read alone
- [x] 3.2 Run a recursive Mix task step of an umbrella as a child process, and check, restore and report the working directory as each step lands (design D6); oracle: `testing/FR-1400/S2`
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- moved/2 returned the result without restoring or failing the step
  Caught-by: packages/gatehouse/test/gatehouse/gates_working_directory_test.exs -- a step that moves the directory is named and the steps after it start in the root
- [x] 3.3 Run the steps a green overload rerun blocked, with no other red blocker, before the verdict (design D7); oracle: `testing/FR-1401/S1` and `S2` in `packages/gatehouse/test/gatehouse/gates_overload_test.exs`
  Fault-injection: packages/gatehouse/lib/gatehouse/gates/overload.ex -- held_back/3 used Enum.any? over blocked_by instead of Enum.all?
  Caught-by: packages/gatehouse/test/gatehouse/gates_overload_test.exs -- a step another red blocks too stays blocked by that red alone

## 4. Every other child

- [ ] 4.1 Replace each `System.cmd`, `Port.open` of a command, `Mix.shell().cmd` and `:os.cmd` in `packages/gatehouse/lib` with `Gatehouse.Child`; oracle: `git grep` of the four forms under `packages/gatehouse/lib` lists only `lib/gatehouse/child.ex`, and the gatehouse suite passes
- [ ] 4.2 The same for `ops/lib`; oracle: the same `git grep` under `ops/lib` lists nothing, and the ops suite passes
- [ ] 4.3 Add the source rule `bare_child` to `Ops.Gates.SourceRules.Core`, flagging the four spawn forms and `File.cd`, `File.cd!` and `:file.set_cwd` outside `lib/gatehouse/child.ex` and the gate's one restore; oracle: `testing/FR-1397/S5` and `testing/FR-1400/S3` in `ops/test/gates/bare_child_test.exs`, and `mix gatehouse.step source_rules` passes on the tree {tier: standard}

## 5. Docs and gates

- [ ] 5.1 Say in `docs/agents/testing-runs.md` what a hung line and a heartbeat mean and that `heavy_run: [hang_minutes:]` bounds gate children too; add a `packages/gatehouse/CHANGELOG.md` entry; oracle: `mix gatehouse.step doc_links` passes {tier: standard}
- [ ] 5.2 Run `mix precommit` and `mix openspec.check`; oracle: both exit 0
