## 1. Start a cut lane again

- [ ] 1.1 Write `coding-loop/FR-12472/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/steward_cut_lane_test.exs`, then read the agent's record in `packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex` and name the rule in the orchestrator skill's `references/lanes.md`. {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/steward_cut_lane_test.exs test/lagrange/loop/steward_killed_lane_test.exs test/lagrange/loop/steward_handback_land_test.exs` is green.
