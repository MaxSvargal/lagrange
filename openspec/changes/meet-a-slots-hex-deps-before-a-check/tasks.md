## 1. Hex packages meet the lock (`coding-loop/FR-12490`)

- [ ] 1.1 Write `coding-loop/FR-12490/S1` to `S3` in `packages/lagrange_loop/test/bring_a_slots_git_deps_to_its_lock_before_a_turn_test.exs`, then read hex rows of the lock in `Lagrange.Loop.SlotDeps`, copy a package from a local source, and sync before the check of a turn. Fault-injection plan: read git rows only; S1 and S2 fail. Leave the sync before the check out; S3 fails. {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/bring_a_slots_git_deps_to_its_lock_before_a_turn_test.exs` is green.

## 2. A skipped guard is unread (`coding-loop/FR-12491`)

- [ ] 2.1 Write `coding-loop/FR-12491/S1` in `packages/lagrange_loop/test/lagrange/loop/task_gate_guards_env_test.exs`, then answer `:unread` for a guard whose findings all say it was skipped. Fault-injection plan: count the skip as a block; S1 fails. {tokens: 10000} {tier: mechanical}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/task_gate_guards_env_test.exs` is green.
