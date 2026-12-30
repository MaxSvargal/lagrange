## 1. Start a cut lane again

- [ ] 1.1 Write `coding-loop/FR-12472/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/steward_cut_lane_test.exs`, then read the agent's record in `packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex` and name the rule in the orchestrator skill's `references/lanes.md`. {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/steward_cut_lane_test.exs test/lagrange/loop/steward_killed_lane_test.exs test/lagrange/loop/steward_handback_land_test.exs` is green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex -- the marker of a started cut is not read
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_cut_lane_test.exs -- "S1 a cut lane goes on in its worktree, once per cut"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex -- a cut lane starts whatever the model answers
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_cut_lane_test.exs -- "S2 while the model does not answer no start is spent and one item names the lanes"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex -- only cuts count towards the bound, not kills
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_cut_lane_test.exs -- "S3 a third cut or kill in six hours is one item and no start"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex -- a task file the steward may not write raises
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_cut_lane_test.exs -- "S3 a lane whose task file is closed to the steward is one item, and the next lane starts"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex -- any end of an agent counts as a cut
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_cut_lane_test.exs -- "S4 a lane that ended, works or is long gone is left alone, and the model is not asked"
