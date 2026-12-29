## 1. Lapse and heartbeat

- [x] 1.1 Write `coding-loop/FR-344/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/claims_lapse_test.exs`; red while `lapsed?/1` requires the reader's host. Then refresh a held claim in `Claims` (the watch tick, `claim` by the holder, `task_commit`), lapse a claim past `claim_lapse` on any host except a `freeze/` holder, and open one orchestrator inbox item per lapsed claim in `Watch`. Verify the test file and `claims_test.exs`. {tokens: 60000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/claims.ex -- the host test is kept in `lapsed?/1`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/claims.ex -- the freeze exemption is removed.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/claims_lapse_test.exs -- `claims_lapse_test.exs`

## 2. Release in bulk

- [x] 2.1 Write `coding-loop/FR-345/S1` to `S4` first in the same file; red while `release` takes one change. Then take `CHANGE...` and `--holder NAME` in `Mix.Tasks.Lagrange.Loop` and a holder filter in `Claims`, continuing past a failure and refusing a `freeze/` claim without its exact holder. Verify the test file. {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/claims.ex -- `drop/4` no longer keeps a `freeze/` claim, so `--force` drops it; and the watch's heartbeat ignores a process working in the lane's checkout
  Caught-by: packages/lagrange_loop/test/lagrange/loop/claims_lapse_test.exs -- "a freeze is dropped only by its exact holder" (coding-loop/FR-345/S3) and "a lane at work in its checkout keeps its claim without a refresh of its own" (coding-loop/FR-344/S2)

## 3. Gates

- [x] 3.1 Run `mix precommit` and `openspec validate lapse-claims-without-a-heartbeat --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
