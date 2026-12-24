## 1. Lanes

- [ ] 1.1 Write `coding-loop/FR-2071/S1` first in `packages/lagrange_loop/test/lagrange/loop/land_handoff_test.exs` (red on the base: the queued lane holds the slot's `_build`), then drop `LaneNew.clone_in/2` from the hand-off in `Lagrange.Loop.Runner`. {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/land_handoff_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:1276 -- a hand-off that still clones the slot's builds leaves `_build` in S1's lane.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/land_handoff_test.exs:66 -- "a queued hand-off lane holds no build".
- [ ] 1.2 Write `coding-loop/FR-2071/S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_lane_build_test.exs` (red on the base: the gate runs in a lane with no `deps/`), then clone the checkout's builds into such a lane before its gates in `Gatehouse.OpenSpec.Land`. {tokens: 40000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/land_lane_build_test.exs` green.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/land.ex:548 -- a landing that skips the copy runs S2's gate step with no `deps/` in the lane.
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/land_lane_build_test.exs:1 -- "the lander gives a lane with no build the checkout's build before its gates".
