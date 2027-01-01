## 1. One command ends a lane

- [x] 1.1 Write `gates/FR-2003/S1` to `S4` first in `packages/gatehouse/test/gatehouse/handback_quick_test.exs`, then run the static steps over the lane's changed files in `packages/gatehouse/lib/gatehouse/handback/quick.ex` behind `mix gatehouse.handback --quick`. {tokens: 60000} {tier: standard}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/handback_quick_test.exs` is green.
  Fault-injection: packages/gatehouse/lib/gatehouse/handback/quick.ex -- a finding in a file the lane left alone counts as the lane's own
  Caught-by: packages/gatehouse/test/gatehouse/handback_quick_test.exs -- gates/FR-2003/S4 a finding in a file the lane left alone is named and does not fail
- [x] 1.2 Write `gates/FR-2003/S5` and `S6` first in `packages/gatehouse/test/gatehouse/handback_quick_test.exs` and `packages/gatehouse_openspec/test/task_tests_test.exs`, then add `--tests`, the callback `task_tests/2` and `packages/gatehouse_openspec/lib/gatehouse/open_spec/task_tests.ex`. {tokens: 25000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && mix test test/task_tests_test.exs` is green.
  Fault-injection: packages/gatehouse/lib/gatehouse/handback/quick.ex -- a run that selected fewer test files than named passes
  Caught-by: packages/gatehouse/test/gatehouse/handback_quick_test.exs -- gates/FR-2003/S6 a test file that did not run is not checked
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/task_tests.ex -- a task ticked before the base counts as ticked by the lane
  Caught-by: packages/gatehouse_openspec/test/task_tests_test.exs -- gates/FR-2003/S5 are those named after Verify by a task ticked since the base
- [x] 1.3 Name the command where the skill `lagrange-lane-protocol` and `packages/gatehouse/usage-rules.md` describe the end of a lane. {no-behavior: text} {tokens: 4000} {tier: light}
  Verify: `cd packages/gatehouse_openspec && mix test test/claude_plugin/lane_push_skill_test.exs` is green.
