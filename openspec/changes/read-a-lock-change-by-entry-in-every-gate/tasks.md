## 1. Changed entries to apps

- [ ] 1.1 Write `testing/FR-1732/S1` and `S2` first in `packages/gatehouse/test/gatehouse/gates_since_test.exs` over a two-app fixture repository; red today. Then add `Locks.apps/3` to `packages/gatehouse/lib/gatehouse/tests/locks.ex` (design D1, D3), drop the lock from `whole?/2` in `packages/gatehouse/lib/gatehouse/tests/settings.ex`, and narrow in `since_paths/2` of `packages/gatehouse/lib/gatehouse/gates.ex`. Verify the file, `locks_test.exs` and `settings_test.exs` pass. {tokens: 30000} {tier: standard}
  Fault-injection plan: packages/gatehouse/lib/gatehouse/gates.ex -- add every app's `mix.exs` for a lock change: S1 fails on the second app
  Oracle: today's whole run passes S2 and fails S1.

## 2. Step keys

- [ ] 2.1 Write `testing/FR-1733/S1` and `S2` first in `packages/gatehouse/test/gatehouse/step_key_test.exs`; red today. Then key steps by the reached entries in `packages/gatehouse/lib/gatehouse/step_key.ex` (design D2). Verify the file and `step_key_reuse_test.exs` pass. {after: 1.1} {tokens: 25000} {tier: standard}
  Fault-injection plan: packages/gatehouse/lib/gatehouse/step_key.ex -- key by entries of every dependency in the lock: S1 fails on the unchanged key
  Oracle: the lock blob in every key passes S2 and fails S1.

## 3. Settings by section

- [ ] 3.1 Write `testing/FR-1734/S1` and `S2` first in `packages/gatehouse/test/gatehouse/gates_since_settings_test.exs` over a two-app fixture repository whose sections are owned by fixture modules; red today. Then add `Gatehouse.Config.sections_changed/2` (design D4), drop `.gatehouse.exs` from `whole?/2` in `packages/gatehouse/lib/gatehouse/tests/settings.ex`, and narrow in `since_paths/2`. Verify the file and `settings_test.exs` pass, and `mix gatehouse.affected --since` on a one-row `openspec:` edit selects the owner's tests, not all. {after: 1.1} {tokens: 30000} {tier: standard}
  Fault-injection plan: packages/gatehouse/lib/gatehouse/gates.ex -- treat an unowned key as owned by nothing: S2 fails as no step runs
  Oracle: today's whole run passes S2 and fails S1.
- [ ] 3.2 Write `testing/FR-1735/S1` and `S2` first in `packages/gatehouse/test/gatehouse/step_key_test.exs`; red today. Then key steps by their owned sections in `packages/gatehouse/lib/gatehouse/step_key.ex` (design D5). Verify the file and `step_key_reuse_test.exs` pass. {after: 2.1, 3.1} {tokens: 25000} {tier: standard}
  Fault-injection plan: packages/gatehouse/lib/gatehouse/step_key.ex -- key every step on every section: S1 fails on the unchanged key
  Oracle: the file blob in every key passes S2 and fails S1.

## 4. Gates

- [ ] 4.1 Run the lane gate and `mix openspec.check`. Verify each exits 0. {after: 3.2} {no-behavior: gate runs} {tokens: 5000} {tier: standard}
