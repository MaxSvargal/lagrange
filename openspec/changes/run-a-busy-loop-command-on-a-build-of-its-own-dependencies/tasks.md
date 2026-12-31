## 1. The build a busy loop command runs on (`coding-loop/FR-12498`)

- [x] 1.1 In `lagrange-mix` take only a cached build whose `deps` link leads to `deps-LOCK` of the checkout's `mix.lock`, name the missing one in the wait, and give the commands that wait for nothing the order own fresh build, fitting build, any build with a line on stderr. {tokens: 25000} {tier: standard}
  Verify: `mix test test/loop_host_mix_test.exs` in `packages/lagrange_host`, scenarios `coding-loop/FR-12498/S1` to `S3`.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:450 -- the script before the change, newest build of any tree
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs:947 -- a loop command with busy seats runs on the newest build of its own dependencies
- [x] 1.2 Keep the newest build on main's `mix.lock` out of the count of four. {tokens: 10000} {tier: standard}
  Verify: `mix test test/loop_host_mix_test.exs` in `packages/lagrange_host`, scenario `coding-loop/FR-12498/S4`.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:450 -- the script before the change, four newest builds only
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs:730 -- the newest build on the mix.lock of main outlives the four newest

## 2. A missed gc of the scratch sweep (`deployment/FR-12313`)

- [x] 2.1 In `lagrange-scratch` start each `gc` with no wait for a seat, name an exit 75 as skipped, and fail the sweep once the checkout's `gc` was missed for over `gc_missed_h` hours. {tokens: 15000} {tier: standard}
  Verify: `mix test test/loop_host_scratch_skip_test.exs` in `packages/lagrange_host`, scenarios `deployment/FR-12313/S1` and `S2`.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-scratch:23 -- the script before the change, one missed gc fails the sweep
  Caught-by: packages/lagrange_host/test/loop_host_scratch_skip_test.exs:96 -- a gc that found no seat and no build is a notice
