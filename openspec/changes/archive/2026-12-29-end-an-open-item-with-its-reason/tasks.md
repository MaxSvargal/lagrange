## 1. An item ends with its reason (`coding-loop/FR-12295`, `coding-loop/FR-2046`, `coding-loop/FR-322`)

- [x] 1.1 Keep one lapsed-claim item per change and close it when the change is claimed again (`coding-loop/FR-12295/S7`, SCR-001). Verify: `mix test test/an_open_item_ends_with_its_reason_test.exs test/lagrange/loop/claims_lapse_test.exs` in `packages/lagrange_loop`. {tier: standard} {tokens: 30000}
      Fault-injection: packages/lagrange_loop/lib/lagrange/loop/inbox.ex -- a claim made again closes no item
      Caught-by: packages/lagrange_loop/test/an_open_item_ends_with_its_reason_test.exs -- a claim made again closes its lapse, and no other change's
- [x] 1.2 Key an ended run's item by its change and close it and the lapsed claim once the change moved on (`coding-loop/FR-12295/S1`, `coding-loop/FR-12295/S2`, `coding-loop/FR-2046/S1`). Verify: `mix test test/an_open_item_ends_with_its_reason_test.exs test/lagrange/loop/watch_ends_dead_runs_test.exs` in `packages/lagrange_loop`. {tier: standard} {tokens: 40000}
      Fault-injection: packages/lagrange_loop/lib/lagrange/loop/inbox.ex -- a later run is no reason to close
      Caught-by: packages/lagrange_loop/test/an_open_item_ends_with_its_reason_test.exs -- an ended run's item closes once its change ran again, was answered or landed
- [x] 1.3 Keep one hand-back item per change, newest branch first (`coding-loop/FR-12295/S6`, SCR-001). Verify: `mix test test/lagrange/loop/handbacks_test.exs` in `packages/lagrange_loop`. {tier: standard} {tokens: 20000}
      Fault-injection: packages/lagrange_loop/lib/lagrange/loop/handbacks.ex -- the item keyed by its branch
      Caught-by: packages/lagrange_loop/test/lagrange/loop/handbacks_test.exs -- the hand-backs of one change are one item naming the newest first
- [x] 1.4 Read a loop whose answer runs as live in the status, the triage, the slot wait and the garbage collection (`coding-loop/FR-12295/S3`, `coding-loop/FR-12295/S4`, `coding-loop/FR-12295/S5`). Verify: `mix test test/an_open_item_ends_with_its_reason_test.exs` in `packages/lagrange_loop`. {tier: standard} {tokens: 40000}
      Fault-injection: packages/lagrange_loop/lib/lagrange/loop/reap.ex -- no answered loop is found
      Caught-by: packages/lagrange_loop/test/an_open_item_ends_with_its_reason_test.exs -- an ended loop whose answer runs reads as live and its failed item closes
- [x] 1.5 Fold the kills of one slice within two minutes into one item (`coding-loop/FR-322/S3`). Verify: `mix test test/lagrange/loop/status_oom_test.exs` in `packages/lagrange_loop`. {tier: standard} {tokens: 30000}
      Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- the item keyed by its unit
      Caught-by: packages/lagrange_loop/test/lagrange/loop/status_oom_test.exs -- units one slice's overrun killed are one item naming slice, peak, limit and units

## 2. The host repairs and converges (`deployment/FR-12242`, `deployment/FR-12243`)

- [x] 2.1 Repair a bare checkout through one helper that removes a stale lock and names any other (`deployment/FR-12242/S1`, `deployment/FR-12242/S2`). Verify: `mix test test/loop_host_bare_checkout_test.exs` in `packages/lagrange_host`. {tier: standard} {tokens: 40000}
      Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-unbare -- the stale lock kept
      Caught-by: packages/lagrange_host/test/loop_host_bare_checkout_test.exs -- an empty config lock a dead process left goes, and the checkout is a work tree again
- [x] 2.2 Drop the inherited `GIT_DIR` in the loop host's `mix` (`deployment/FR-12242/S3`). Verify: `mix test test/loop_host_mix_local_test.exs` in `packages/lagrange_host`. {tier: standard} {tokens: 20000}
      Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- the unset line removed
      Caught-by: packages/lagrange_host/test/loop_host_mix_local_test.exs -- a git init a command runs under a linked worktree's hook leaves the shared repository a work tree
- [x] 2.3 Run a converge's setup without a seat, within one limit, after the settings that need no build (`deployment/FR-12243/S1`, `deployment/FR-12243/S2`, `deployment/FR-12243/S3`). Verify: `mix test test/loop_host_mix_test.exs test/loop_host_gate_before_setup_test.exs` in `packages/lagrange_host`. {tier: standard} {tokens: 40000}
      Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-checkout-setup -- the bypass not exported
      Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs -- with every slot taken and no room, a converge's setup starts at once and ends
