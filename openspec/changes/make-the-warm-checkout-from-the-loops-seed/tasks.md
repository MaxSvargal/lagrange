## 1. The shim makes the warm checkout (`deployment/FR-12240`)

- [ ] 1.1 Write `deployment/FR-12240/S1` to `S3` first in `packages/lagrange_host/test/loop_host_mix_local_test.exs`, then make, fill and remove the warm checkout in `lagrange-mix`, and have the role write `LAGRANGE_MIX_WARM_SEED`. {tokens: 40000} {tier: standard}
  Fault-injection: keep the caller's `GIT_DIR` or `MIX_BUILD_ROOT` (S1 red); never fill again (S2 red); raise the 7 days (S3 red); drop the template line (`deployment/FR-1676/S5` red).
  Caught-by: `deployment/FR-12240/S1`, `deployment/FR-12240/S2`, `deployment/FR-12240/S3`.
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test test/loop_host_mix_local_test.exs test/loop_host_mix_test.exs` green.
