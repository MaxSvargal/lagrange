## 1. Behaviour (`coding-loop/FR-2241`)

- [x] 1.1 Write `coding-loop/FR-2241/S1` to `S3` in `packages/lagrange_loop/test/bring_a_slots_git_deps_to_its_lock_before_a_turn_test.exs`, red on the base. Then `Lagrange.Loop.SlotDeps` and its calls in the runner's `start_task/4` and `answer/4`. Fault-injection plan: make the runner's `sync_deps/3` return `:ok` without a check (S1 and S3 fail); make `SlotDeps.sync/2` skip the refetch (S2 fails). {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/bring_a_slots_git_deps_to_its_lock_before_a_turn_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:3305 -- answered the sync without a check; then `slot_deps.ex` skipped the refetch
  Caught-by: packages/lagrange_loop/test/bring_a_slots_git_deps_to_its_lock_before_a_turn_test.exs:13 -- S1 and S3 failed under the first, S2 and S3 under the second
  Notes: landed before this record; the faults were injected again on 2026-12-30.

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate bring-a-slots-git-deps-to-its-lock-before-a-turn --strict`, and the precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
