## 1. Claims and locks (`coding-loop/FR-10153`, `coding-loop/FR-10154`)

- [ ] 1.1 Write `coding-loop/FR-10153/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/claim_derivation_test.exs`, red on the base; then resolve change-relative paths and globs in `named/3` of `packages/lagrange_loop/lib/lagrange/loop/locks.ex` (design D1, D2). Fault-injection plan: resolve every path root-relative (caught by S1); keep the glob literal (caught by S2). {tokens: 30000} {tier: standard}
- [ ] 1.2 After SCR-002 of `start-a-loop-when-a-change-is-approved` is accepted, edit the `coding-loop/FR-016/S7` test in `packages/lagrange_loop/test/lagrange/loop/locks_test.exs` to `coding-loop/FR-10154/S1` (both start) and drop the `migration` lock from `of/2` (design D3). Fault-injection plan: put the migration lock back in `of/2` (caught by FR-10154/S1). {tokens: 15000} {tier: standard}

## 2. Idle causes (`coding-loop/FR-10155`)

- [ ] 2.1 Write `coding-loop/FR-10155/S1` in `packages/lagrange_loop/test/lagrange/loop/seat_wait_cause_test.exs`; then match the watch's waiting prefixes first in `cause/1` of `packages/lagrange_loop/lib/lagrange/loop/seat.ex` (design D4). Fault-injection plan: drop the claim prefix branch (caught by S1, the gate holder reads as `gate_wait`). {tokens: 15000} {tier: standard}

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix compile --warnings-as-errors` in `packages/lagrange_loop`, `mix format --check-formatted`, `mix openspec.check` and `openspec validate claim-only-what-a-change-writes --strict`. Verify each exits 0. {tokens: 10000} {tier: gate}
