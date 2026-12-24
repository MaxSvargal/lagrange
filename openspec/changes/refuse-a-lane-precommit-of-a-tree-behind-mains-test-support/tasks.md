## 1. Row keys (`deployment/FR-1607`)

- [ ] 1.1 Write `deployment/FR-1607/S1` and `S2` first in `packages/lagrange_host/test/loop_host_lane_gate_relevant_test.exs` (render style of the lane-gate settings tests); then add the row keys, the template lines and the defaults. Fault-injection plan: write the variables for every row (caught by S2); drop the globs (caught by S1). {tokens: 25000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test test/loop_host_lane_gate_relevant_test.exs` green (on the check host).

## 2. The behind check (`deployment/FR-1608`)

- [ ] 2.1 Write `deployment/FR-1608/S1` to `S4` first in `packages/lagrange_host/test/loop_host_lane_gate_behind_test.exs` (a fixture mirror and bundles, no seat); then add the check after the probe in `lagrange-lane-gate`, the refusal line and the merge mode. Fault-injection plan: compare by file count (caught by S3); refuse when the commit is in the bundle (caught by S2); record a verdict in merge mode (caught by S4); take a seat before refusing (caught by S1). {tokens: 45000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test test/loop_host_lane_gate_behind_test.exs` green (on the check host).

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate refuse-a-lane-precommit-of-a-tree-behind-mains-test-support --strict` and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
