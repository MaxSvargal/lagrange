## 1. Claim and release for a named branch

- [x] 1.1 Write `coding-loop/FR-391/S1` to `S7` first in `packages/lagrange_loop/test/lagrange/loop/claim_branch_test.exs`; red while `claim` and `release` take no `--branch`. Then add the flag to both in `Mix.Tasks.Lagrange.Loop` (usage text included), a claimant checked by branch alone and a name check in `Claims`, and a claim that records no checkout. Verify the test file and `claims_test.exs`. {tokens: 60000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/claims.ex -- the name check is removed.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/claims.ex -- the ownership test compares the host again.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/claim_branch_test.exs -- `claim_branch_test.exs`

## 2. Claims in status and inbox

- [x] 2.1 Write `coding-loop/FR-392/S1` to `S3` first in the same file; red while `status` and `inbox` name no claim. Then add a listing with details to `Claims`, the claims section and the `claims` JSON list to `Status`, and the `claim` rows to `Inbox`, leaving the loop's own claims and lapsed ones out. Verify the test file and the status and inbox tests. {tokens: 50000}
  Fault-injection: packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex -- the inbox claim rows keep the loop's own claim (`c.branch != loop` dropped)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/claim_branch_test.exs -- "inbox shows a lane's claim, not the loop's, and runs no on_wait" (coding-loop/FR-392/S2)

## 3. Gates

- [x] 3.1 Run `mix precommit` and `openspec validate claim-a-change-for-a-named-branch --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
