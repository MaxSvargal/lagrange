## 1. The build a busy loop command runs on (`coding-loop/FR-12496`)

- [ ] 1.1 In `lagrange-mix` take only a cached build whose `deps` link leads to `deps-LOCK` of the checkout's `mix.lock`, name the missing one in the wait, and give the commands that wait for nothing the order own fresh build, fitting build, any build with a line on stderr. {tokens: 25000} {tier: standard}
  Verify: `mix test test/loop_host_mix_test.exs` in `packages/lagrange_host`, scenarios `coding-loop/FR-12496/S1` to `S3`.
- [ ] 1.2 Keep the newest build on main's `mix.lock` out of the count of four. {tokens: 10000} {tier: standard}
  Verify: `mix test test/loop_host_mix_test.exs` in `packages/lagrange_host`, scenario `coding-loop/FR-12496/S4`.

## 2. A missed gc of the scratch sweep (`deployment/FR-12313`)

- [ ] 2.1 In `lagrange-scratch` start each `gc` with no wait for a seat, name an exit 75 as skipped, and fail the sweep once the checkout's `gc` was missed for over `gc_missed_h` hours. {tokens: 15000} {tier: standard}
  Verify: `mix test test/loop_host_scratch_skip_test.exs` in `packages/lagrange_host`, scenarios `deployment/FR-12313/S1` and `S2`.
