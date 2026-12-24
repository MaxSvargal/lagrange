## 1. Closure of data files and support modules (`testing/FR-1592`)

- [x] 1.1 Write `testing/FR-1592/S1` to `S4` first in `packages/gatehouse/test/gatehouse/tests/closure_data_files_test.exs`; S1 and S2 are red on the base. Then add the reference scan for config data paths and support modules to the closure. Fault-injection plan: treat every config file as global (caught by S1); drop the support edge (caught by S2); narrow a declared global (caught by S3); ignore run-time paths (caught by S4). {tokens: 45000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH=../../deps mix test test/gatehouse/tests/closure_data_files_test.exs` green (on the check host).
  Not run in the lane (operator mode): the orchestrator runs it and the fault injections.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/closure.ex -- `narrow_globals/1` keeps every global; second, `narrowable?/2` ignores `declared_globals`; third, `Reach.dir_literal?/1` false
  Caught-by: packages/gatehouse/test/gatehouse/tests/closure_data_files_test.exs:65 -- "a data file selects its reader" and :76 (first fault); :94 -- "a declared global stays wide" (second fault); :107 -- "a run-time path widens to its directory" (third fault)

## 2. The named-file gate (`testing/FR-1593`)

- [x] 2.1 Write `testing/FR-1593/S1` and `S2` first in `packages/lagrange_host/test/loop_host_lane_gate_files_test.exs`; then add the `files:` gate kind to `lagrange-lane-gate` and its usage line. Fault-injection plan: run the precommit steps too (caught by S1); accept `..` paths (caught by S2). {tokens: 25000}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test test/loop_host_lane_gate_files_test.exs` green (on the check host).
  Not run in the lane (operator mode). The `files:` gate kind was already in `lagrange-lane-gate` (`deployment/FR-1623`, commit 3faf627be6): its S1 test checks the mix lines are exactly the named files with no other step, its S3 test refuses `..` before a seat. Both tests now carry `testing/FR-1593/S1` and `S2`; no script change.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- the `files:` arm runs the precommit steps too; second, `files_of` accepts `..`
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_files_test.exs:124 -- "the named files run in the directories that hold their test/, a line where given" (first fault); :163 -- "a list that names no test file inside the tree is refused before any seat" (second fault)

## 3. The selection share (`testing/FR-1594`)

- [x] 3.1 Write `testing/FR-1594/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/selection_share_test.exs`; then add `selected: N/M` to the record and the share line to the weekly figures. Fault-injection plan: write only N (caught by S1); count partial selections as whole (caught by S2). {tokens: 20000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH=../../deps mix test test/gatehouse/tests/selection_share_test.exs` green (on the check host).
  Not run in the lane (operator mode): the orchestrator runs it and the fault injections.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/affected.ex -- `record_selection/3` writes `N` without `/M`; second, `whole_share/1` counts every row as whole
  Caught-by: packages/gatehouse/test/gatehouse/tests/selection_share_test.exs:17 -- "a precommit's record carries its selection" (first fault); :40 -- "the weekly share counts the whole selections" (second fault)

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate select-only-the-tests-that-use-a-config-data-file-or-support-module --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
