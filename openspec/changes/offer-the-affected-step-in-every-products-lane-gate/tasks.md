## 1. The affected step name (`testing/FR-1590`)

- [ ] 1.1 Write `testing/FR-1590/S1` to `S3` first in `packages/lagrange_host/test/loop_host_lane_gate_affected_step_test.exs` (seam style of `loop_host_lane_gate_commit_test.exs`); S1 and S3 are red on the base. Then add the fallback to the run line and the step list to the refusal and the usage line of `lagrange-lane-gate`. Fault-injection plan: drop the fallback (caught by S1); let the fallback shadow a declared step (caught by S2); refuse without the names (caught by S3). {tokens: 25000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test test/loop_host_lane_gate_affected_step_test.exs` green (on the check host).

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate offer-the-affected-step-in-every-products-lane-gate --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
