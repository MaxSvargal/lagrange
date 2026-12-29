## 1. Closure of data files and support modules (`testing/FR-1592`)

- [x] 1.1 Write `testing/FR-1592/S1` to `S4` first in `packages/gatehouse/test/gatehouse/tests/closure_data_files_test.exs`; S1 and S2 are red on the base. Then add the reference scan for config data paths and support modules to the closure. Fault-injection plan: treat every config file as global (caught by S1); drop the support edge (caught by S2); narrow a declared global (caught by S3); ignore run-time paths (caught by S4). {tokens: 45000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH=../../deps mix test test/gatehouse/tests/closure_data_files_test.exs` green (on the check host).
  The suite and the faults below ran on macOS on 2026-12-29, not on the check host: the suite green, each fault red.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/closure.ex:156 -- `narrow_globals/1` keeps every global (run 2026-12-29)
  Caught-by: packages/gatehouse/test/gatehouse/tests/closure_data_files_test.exs:65 -- "a data file selects its reader"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/closure.ex:167 -- `narrowable?/2` ignores `declared_globals` (run 2026-12-29)
  Caught-by: packages/gatehouse/test/gatehouse/tests/closure_data_files_test.exs:94 -- "a declared global stays wide"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/reach.ex:585 -- `dir_literal?/1` is false for every path (run 2026-12-29)
  Caught-by: packages/gatehouse/test/gatehouse/tests/closure_data_files_test.exs:107 -- "a run-time path widens to its directory"

## 2. The named-file gate (`testing/FR-1593`)

- [x] 2.1 Write `testing/FR-1593/S1` and `S2` first in `packages/lagrange_host/test/loop_host_lane_gate_files_test.exs`; then add the `files:` gate kind to `lagrange-lane-gate` and its usage line. Fault-injection plan: run the precommit steps too (caught by S1); accept `..` paths (caught by S2). {tokens: 25000}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test test/loop_host_lane_gate_files_test.exs` green (on the check host).
  The faults below ran on macOS on 2026-12-29, not on the check host, and each was red; of the clean suite only "a files run records its cost" is red there, for its record needs Linux. The `files:` gate kind was already in `lagrange-lane-gate` (`deployment/FR-1623`, commit 3faf627be6): its S1 test checks the mix lines are exactly the named files with no other step, its S3 test refuses `..` before a seat. Both tests now carry `testing/FR-1593/S1` and `S2`; no script change.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:2935 -- the `files:` arm runs the precommit too (run 2026-12-29)
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_files_test.exs:124 -- "the named files run in the directories that hold their test/, a line where given"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:314 -- `files_of` accepts `..` (run 2026-12-29)
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_files_test.exs:163 -- "a list that names no test file inside the tree is refused before any seat"

## 3. The selection share (`testing/FR-1594`)

- [x] 3.1 Write `testing/FR-1594/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/selection_share_test.exs`; then add `selected: N/M` to the record and the share line to the weekly figures. Fault-injection plan: write only N (caught by S1); count partial selections as whole (caught by S2). {tokens: 20000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH=../../deps mix test test/gatehouse/tests/selection_share_test.exs` green (on the check host).
  The suite and the faults below ran on macOS on 2026-12-29, not on the check host: the suite green, each fault red.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/affected.ex:135 -- `record_selection/3` writes `N` without `/M` (run 2026-12-29)
  Caught-by: packages/gatehouse/test/gatehouse/tests/selection_share_test.exs:17 -- "a precommit's record carries its selection"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/affected.ex:170 -- `whole_share/1` counts every row as whole (run 2026-12-29)
  Caught-by: packages/gatehouse/test/gatehouse/tests/selection_share_test.exs:40 -- "the weekly share counts the whole selections"

## 4. Gates

- [x] 4.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate select-only-the-tests-that-use-a-config-data-file-or-support-module --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
  Verified: `mix precommit` ran on 2026-12-29 on tree 7a2f90ce1de6, which holds this change: every step passed or warned but `rule_checks` (two rule lines of `main`, since marked) and `shellcheck` (its binary was not on the PATH), and both passed when run again on tree 035c6baae6d4. On that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions. The lane gate on the check host stopped at `readonly`, silent past 900 s, before its later steps: a full run there moved to task 49.1 of `verify-finished-changes-on-their-hosts`.
