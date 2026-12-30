## 1. Let finished work land by itself

- [ ] 1.1 Write `deployment/FR-12301/S1` to `S3` first in `packages/lagrange_host/test/loop_host_lane_gate_anon_test.exs`, then count a run and the growth still due at the anonymous memory in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`. {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_lane_gate_anon_test.exs test/loop_host_lane_gate_pressure_test.exs` is green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1785 -- a row counted at its peak
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_anon_test.exs:186 -- S1, refused under the peak 6200 MB
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1787 -- the largest row of a gate kept
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_anon_test.exs:198 -- S2, refused under the peak 18369 MB
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1811 -- the growth due taken from MemoryCurrent
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_anon_test.exs:213 -- S3, the claim was admitted
- [ ] 1.2 Write `deployment/FR-12302/S1` to `S3` first in `packages/lagrange_host/test/loop_host_lane_gate_anon_test.exs` and `packages/lagrange_host/test/loop_host_mix_test.exs`, then hold the lane claims of the account back in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` and ask with `--wait` in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix`. {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_lane_gate_anon_test.exs test/loop_host_mix_test.exs` is green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:845 -- no landing of another repository found
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_anon_test.exs:235 -- S1, the lane of other was admitted
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:849 -- the hold had no end
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_anon_test.exs:235 -- S2, the lane of other was refused
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:934 -- the landing asked again without --wait
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs:363 -- S3, no --wait in the claims
- [ ] 1.3 Write `coding-loop/FR-12461/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/steward_handback_land_test.exs`, then keep the output and ask in `packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex`. {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/steward_handback_land_test.exs` is green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex:270 -- a lane left for later counted from this pass, not from the first
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_handback_land_test.exs:255 -- S2, no item was opened
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex:257 -- the log kept only the last lines
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_handback_land_test.exs:238 -- S1, the kept size
- [ ] 1.4 Write `coding-loop/FR-12462/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/product_person_marker_test.exs` and `packages/gatehouse_openspec/test/gatehouse/open_spec/person_queue_product_marker_test.exs`, then read the tag in `packages/gatehouse_openspec/lib/gatehouse/open_spec/tasks.ex` for the plan and the queue. {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/product_person_marker_test.exs` and `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/person_queue_product_marker_test.exs` are green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/tasks.ex:356 -- the plan no longer reads the tag
  Caught-by: packages/lagrange_loop/test/lagrange/loop/product_person_marker_test.exs:32 -- S1, tasks 1.2, 1.3 and 1.5 went to a coder
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/person_queue.ex:268 -- the queue no longer reads the tag
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/person_queue_product_marker_test.exs:47 -- S2, the queue was empty
- [ ] 1.5 Write `coding-loop/FR-12463/S1` first in `packages/lagrange_loop/test/lagrange/loop/seat_lanes_fallback_test.exs`, then cap the lanes in `packages/lagrange_loop/lib/lagrange/loop/seat.ex` by the pool of `packages/lagrange_loop/lib/lagrange/loop/host_profile.ex`. {tokens: 15000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/seat_lanes_fallback_test.exs test/lagrange/loop/watch_target_test.exs` is green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/seat.ex:57 -- the lanes were not capped by the pool
  Caught-by: packages/lagrange_loop/test/lagrange/loop/seat_lanes_fallback_test.exs:93 -- S1, 40 lanes instead of 2
