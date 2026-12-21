# Tasks

Owner order of 2026-12-18 (lane lgstaticland-1218); see proposal.md for the evidence.

## 1. No landing route leaves main statically red

- [x] 1.1 `mix gatehouse.hotfix.land` runs the static steps on the merged tree after its compile, `--skip-tests` too, and exits 16 on red. Verify `gates/FR-1992/S1`: `mix test test/gatehouse/hotfix_land_test.exs` in packages/gatehouse green. {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/hotfix_land.ex:23 -- dropped `static` from `@steps`; S1 and both plan tests failed
  Caught-by: packages/gatehouse/test/gatehouse/hotfix_land_test.exs:152 -- a merged tree that does not parse lands nothing, --skip-tests too
- [x] 1.2 The loop lander runs the static steps on the rebased head and refuses red. Verify `gates/FR-1992/S2`: `mix test test/lagrange/loop/land_static_test.exs` in packages/lagrange_loop green. {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/land.ex:160 -- defaulted `:static` to false; S2 failed
  Caught-by: packages/lagrange_loop/test/lagrange/loop/land_static_test.exs:36 -- a fixture that does not parse stops the landing and main stays
- [x] 1.3 `mix lagrange.ship` runs the static steps after its compile and keeps a red branch. Verify `gates/FR-1992/S3`: `mix test ops/test/land_test.exs` green. {tier: standard}
  Fault-injection: ops/lib/ship.ex:161 -- replaced the `static` clause with `true`; S3 failed
  Caught-by: ops/test/land_test.exs:346 -- a branch that leaves a file that does not parse stays, the next one lands
- [ ] 1.4 `trainq express` runs the static steps on the merged tree of its branches before it starts the train. {later: docs/agents/later.md the train's gate is in lgtrain.sh outside the repository; the merged-tree build belongs in trainq's cheap check path} {tier: deep}
- [x] 1.5 The precommit `format` step refuses any unparseable tracked `.ex` or `.exs` file. Verify `gates/FR-1993/S1` and `S2`: `mix test test/gatehouse/static_check_test.exs` in packages/gatehouse green. {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/steps.ex:82 -- removed the `StaticCheck.parse!()` call; S2 failed
  Caught-by: packages/gatehouse/test/gatehouse/static_check_test.exs:27 -- the precommit format step refuses an unparseable tracked file

## 2. A red main never counts against an agent

- [x] 2.1 A red whose findings all lie outside the task's diff is `red_main`, parks as main's and resumes when main's static steps are green. Verify `coding-loop/FR-10187/S1`: `mix test test/lagrange/loop/main_static_test.exs` in packages/lagrange_loop green. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:6975 -- replaced the `red_main` clause's condition with `false`; S1 failed
  Caught-by: packages/lagrange_loop/test/lagrange/loop/main_static_test.exs:21 -- a red whose findings all lie outside the task's diff is red_main
- [x] 2.2 The watch judges each main tip once with the static steps and a red tip opens the main repair. Verify `coding-loop/FR-10188/S1`: `mix test test/lagrange/loop/main_static_test.exs` in packages/lagrange_loop green. {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/main_static.ex:46 -- replaced the known-tip guard with `false`; S1 failed
  Caught-by: packages/lagrange_loop/test/lagrange/loop/main_static_test.exs:37 -- each tip is judged once and a red tip is the main repair's proof
- [x] 2.3 The watch tick never waits on the main static check: it starts the check of the tip off the tick under one lock per root and a later tick reads the verdict. Verify `coding-loop/FR-10188/S1`: `mix test test/lagrange/loop/main_static_test.exs` in packages/lagrange_loop green. {tier: standard} {subject: Run the main static check off the watch tick}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/main_static.ex:65 -- replaced `Task.start(fn -> judge(...) end)` with a direct `judge(root, tip, check)`; S1 failed "the tick waited on the static check"
  Caught-by: packages/lagrange_loop/test/lagrange/loop/main_static_test.exs:37 -- each tip is judged once off the tick and a red tip is the main repair's proof

## 3. Pin raises need no hand steps

- [x] 3.1 The upgrade reads sources only when a step applies, without a per-file timeout, naming every unparseable file. Verify `platform/FR-373/S1` and `S2`: `mix test test/lagrange/product/upgrade/source_read_test.exs` in packages/lagrange_kernel green. {tier: standard}
  Fault-injection: packages/lagrange_kernel/lib/lagrange/product/upgrade.ex:42 -- restored the old `run/5` and `include_sources/1`; S1 and S2 failed
  Caught-by: packages/lagrange_kernel/test/lagrange/product/upgrade/source_read_test.exs:29 -- a step that applies reads every source and names each one that does not parse
- [x] 3.2 `mix lagrange.upgrade` keeps the raised pin when its precommit is red only outside its diff. Verify `coding-loop/FR-10187/S2`: `mix test test/mix/tasks/lagrange_upgrade_restore_test.exs` in packages/lagrange_gen green. {tier: standard}
  Fault-injection: packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex:518 -- dropped the `main_red/1` call; S2 failed
  Caught-by: packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_restore_test.exs:152 -- a precommit red only in files the run did not touch keeps the raised pin
