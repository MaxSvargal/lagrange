## 1. A red run keeps its directory

- [ ] 1.1 Write `coding-loop/FR-820/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/lanes_red_run_dir_test.exs` (app `gatehouse`): `run_lanes` over one failing lane and over one passing lane, `TMPDIR` private; red on the base, where both directories are removed. Then make `Gatehouse.Tests.Lanes.with_run_dir/2` remove the directory only for a green result and keep it when `fun` returns red or raises (D1). Verify: the test file green, and the 43 `lanes*`, `red_stop` and `only_tags` tests that were green stay green. Fault-injection plan: the removal made unconditional; S1 fails. Oracle: asserting only that `gl-*` exists passes with an empty directory, so S1 reads the log file the lane line printed and checks its content. {tokens: 60000} {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- `with_run_dir/2` removes the directory whatever `fun` returned
  Caught-by: coding-loop/FR-820/S1

- [ ] 1.2 In the same file, a second fault for S2: the removal dropped altogether. Verify S2 red on that fault, green restored. Oracle: a test that checks only the run's own directory name passes when another run's directory is the one left; S2 matches the pid in the name. {tokens: 20000}
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- the `after` removal of `with_run_dir/2` deleted
  Caught-by: coding-loop/FR-820/S2

## 2. Refuse only what a run cannot pass

- [ ] 2.1 Write `coding-loop/FR-821/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/ready_followup_test.exs` (app `lagrange_loop`), with a fixture worktree whose `_build` has one dangling link and another with one `no_shared_object` dependency and `:cmd` and `:free` injected; red on the base, where S2 and S3 are refused. Then make `Lagrange.Loop.Ready.check/2` return `{:ok, warnings}` with `:no_shared_object` findings as warnings and refuse on `:dangling` only, and have `Lagrange.Loop.Gate.check/4` write the warning lines and the `ready: warnings KIND=N` line at the head of the log (D2). Verify: the file green, plus `ready_worktree_test.exs` and the 12 files that call `Gate.check` unchanged (the `ready_worktree_test.exs` case that expects a refusal for an unbuilt shared object is the one the owner's decision changes; it is listed in the hand-back, not edited here). Fault-injection plan: refuse every finding again; S2 fails. Oracle: a test that only checks `environment: nil` passes with the warning lines missing, so S2 and S3 read the log head. {tokens: 80000} {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/worktree_ready.ex -- the build part of `check/2` refuses on every finding kind as before, and `Lagrange.Loop.Ready.check/2` returns what it reports (SCR-001)
  Caught-by: coding-loop/FR-821/S2

- [ ] 2.2 In the same file, a second fault for S1 and S3: the dangling kind treated as a warning, and the count line omitted. Verify S1 red on the first, S3 red on the second. Oracle: counting lines with `String.contains?` passes `ready: warnings no_shared_object=1`; S3 compares the whole line for a count of 2. {tokens: 30000}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/worktree_ready.ex -- `:dangling` findings returned as warnings by the build part (SCR-001)
  Caught-by: coding-loop/FR-821/S1

## 3. The flag

- [ ] 3.1 Write `coding-loop/FR-822/S1` first in the file of task 2.1: a `Gate.check/4` call with `ready: false` over a worktree with unfetched dependencies and an injected `:cmd` that records calls; red on the base, where no line is written. Then write the skip line to the log in `Lagrange.Loop.Gate.check/4` and pass `--skip-ready-check` to the child argv when `ready: false` was given explicitly (D3). Verify S1 green and `ready_skip_test.exs` green. Fault-injection plan: the line left out; S1 fails. Oracle: a test that checks the fetch did not run passes without the record, so S1 also reads the log. {tokens: 40000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gate.ex -- the skip line not written when `ready: false`
  Caught-by: coding-loop/FR-822/S1

- [ ] 3.2 Write `coding-loop/FR-822/S2` first in `packages/gatehouse/test/mix/tasks/gatehouse_skip_ready_test.exs` (app `gatehouse`): `mix gatehouse.run` and `mix gatehouse.remote` with the switch, the seat injected; red on the base, where `OptionParser` refuses the switch. Then add `skip_ready_check: :boolean` to both switch lists and print the skip line. Verify S2 and the existing `gatehouse_remote_test.exs` green. Fault-injection plan: the switch removed from `gatehouse.remote`; S2 fails on its half. Oracle: only checking the exit status passes if the line is missing, so S2 reads the output. {tokens: 40000} {tier: standard}
  Fault-injection: packages/gatehouse/lib/mix/tasks/gatehouse.remote.ex -- `skip_ready_check` removed from the strict switch list
  Caught-by: coding-loop/FR-822/S2

- [ ] 3.3 Write `coding-loop/FR-822/S3` first in `packages/lagrange_host/test/loop_host_lane_gate_skip_ready_test.exs` (app `lagrange_host`), in the style of `loop_host_lane_gate_warm_test.exs`: the entry run with a fake seat and the flag; red on the base, where the usage line refuses it. Then let the entry's argument check accept `--skip-ready-check` after GATE and write the skip line to the run log, and let `Gatehouse.HeavyRun.Remote.start/4` pass the flag through when asked (D3). Verify S3 green and the lane-gate tests green. Fault-injection plan: the argument check left as before; S3 fails. Oracle: a fake `ssh` that exits 0 hides a usage refusal, so the test reads the entry's own output. {tokens: 50000} {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- the flag not accepted in the `precommit | prepush` argument check
  Caught-by: coding-loop/FR-822/S3

## 4. Measure

- [ ] 4.1 One day after this change lands on 130, count the finding kinds in one walk: `grep -c 'ready: warning no_shared_object'` and `grep -c 'points at a file that is missing'` over `/home/dev1/loops/_loop/gates` and `/tmp/lagrange-gates`, the `ready check skipped` lines, and the `/tmp/gl-*` count. Write the numbers in `measurements.md` of this change. Verify the file holds one number per kind and the date. {tokens: 15000} {no-behavior: measurement; no logic} {tier: standard}

## 5. Gates

- [ ] 5.1 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate keep-a-red-runs-log-and-refuse-only-unpassable-faults --strict`. Verify each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
