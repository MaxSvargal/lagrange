## 1. Behaviour (`coding-loop/FR-2244`, `coding-loop/FR-2245`)

- [ ] 1.1 Write `coding-loop/FR-2244/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/slot_branch_holder_test.exs` over a fixture repository whose pool slots are real git worktrees; both are red on the base, where the take switches slot 1 and git refuses the branch slot 2 has checked out. Then make `Slot.take/3` consider only the slot of the pool that has the branch, under the take lock, and pass the branch from `Worktree.create/5` and `Worktree.checkout/4` through `Slot.wait/3` (`packages/lagrange_loop/lib/lagrange/loop/slot.ex`, `packages/lagrange_loop/lib/lagrange/loop/worktree.ex`, design D1). Fault-injection plan: take from `1..size` whatever the branch; S1 and S2 fail. {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/slot_branch_holder_test.exs` green.
- [ ] 1.2 Write `coding-loop/FR-2245/S1` first in the same file: a pool of 1 slot whose owner loop ended and whose hold names a live `sleep` with its cwd in the slot; red on the base, which reclaims the slot and TERMs the process. Then add `Gc.reclaimable?/2` and use it in the take's reclaim and the waiting line in `packages/lagrange_loop/lib/lagrange/loop/runner.ex` (design D2), and give the holder of `packages/lagrange_loop/test/lagrange/loop/slot_release_test.exs` a hold file naming a gone process, as an ended loop's is. Fault-injection plan: reclaim by `Gc.gone_holder?/1` alone in the runner; S1 fails. Second: drop `Slot.live?/1` from `Gc.reclaimable?/2`; S1 fails. {tokens: 30000} {tier: standard}
  Verify: the same test file and `slot_release_test.exs` green.

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate take-the-slot-that-holds-the-branch --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}

## 3. Evidence

- [ ] 3.1 {no-behavior: record} After the deploy, record in design.md, `## Evidence`, with `MEASURED <date>`, the count on host 178 over 7 days of `delivery_failed` events whose reason holds "is already used by worktree" and of runs ending `{:agent_exit, 143, ...}` within a minute of a `slot_reclaimed` event on their slot; target 0 each. {tokens: 5000} {tier: standard}
