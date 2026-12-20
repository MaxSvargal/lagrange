# Tasks

Orchestrator order of 2026-12-18 (lane lgperms-1218); see design.md for the evidence.

## 1. Pool accounts share slots and lanes

- [ ] 1.1 The slot prepare replaces another account's `deps/` files with its own copies (`coding-loop/FR-10190`). Verify: `mix test test/lagrange/loop/slot_deps_owner_test.exs` in packages/lagrange_loop green. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/slot.ex -- `own_deps/2` not called and returning `[]` without copying; the inode stayed
  Caught-by: packages/lagrange_loop/test/lagrange/loop/slot_deps_owner_test.exs -- each deps file another account owns becomes this account's copy
- [ ] 1.2 A build root's dangling links are repointed before every turn (`coding-loop/FR-10191`). Verify: `mix test test/lagrange/loop/build_per_account_test.exs` in packages/lagrange_loop green. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex -- the relink back inside the copy chain; a kept root's link stayed dangling
  Caught-by: packages/lagrange_loop/test/lagrange/loop/build_per_account_test.exs -- a kept root's link that resolves to nothing is pointed at the worktree's target
- [ ] 1.3 `lagrange-as` runs with umask 002 and git trusting every repository (`coding-loop/FR-10192`). Verify: `mix test test/lagrange_as_test.exs` in packages/lagrange_host green. {tier: deep}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/toolchain/templates/lagrange-as.j2 -- dropped `umask 002;`; the probe printed 0022
  Caught-by: packages/lagrange_host/test/lagrange_as_test.exs -- both branches run with umask 002 and git trusting every repository
- [ ] 1.4 `approve` in a watch's root commits in its own checkout, pushes and removes it (`coding-loop/FR-10193`). Verify: `mix test test/lagrange/loop/approve_detached_test.exs test/lagrange/loop/watch_root_commit_test.exs` in packages/lagrange_loop green. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex -- the watch-root branch raising the refusal again; the test saw the Mix.Error
  Caught-by: packages/lagrange_loop/test/lagrange/loop/approve_detached_test.exs -- in a watch's root the approval is pushed from a checkout it removes
- [ ] 1.5 The profile records the row's slots and status names a drift (`coding-loop/FR-10194`). Verify: `mix test test/lagrange/loop/host_profile_slots_drift_test.exs` in packages/lagrange_loop and `mix test test/loop_host_profile_render_test.exs` in packages/lagrange_host green. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/host_profile.ex -- `slots_drift/1` comparing the row with itself; no line for 8 against 12
  Caught-by: packages/lagrange_loop/test/lagrange/loop/host_profile_slots_drift_test.exs -- a profile whose slots differ from its row's is named with both
