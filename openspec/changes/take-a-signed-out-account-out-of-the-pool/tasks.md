## 1. Out of the pool

- [ ] 1.1 Write `coding-loop/FR-890/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/signed_out_account_test.exs` (two account dirs, a scripted agent, a scripted clock); both are red on the base, which retries the account after each `limit_wait`. Then skip the account and lift its hold on a credentials change in `packages/lagrange_loop/lib/lagrange/loop/accounts.ex` and `packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex`, and open the person item (design D1, D2). Verify the new file and `accounts_test.exs` pass. Oracle: a hold that lifts by time lets the account be tried four times in S1. {tokens: 25000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex -- the sign-in hold lifted at its time, as today
  Caught-by: packages/lagrange_loop/test/lagrange/loop/signed_out_account_test.exs -- "coding-loop/FR-890/S1 the second refusal takes the account out"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/accounts.ex -- the item not closed when the credentials file appears
  Caught-by: packages/lagrange_loop/test/lagrange/loop/signed_out_account_test.exs -- "coding-loop/FR-890/S2 a sign-in brings it back and closes the item"

## 2. Gates

- [ ] 2.1 Run the lane gate on the check host, `mix gatehouse.openspec.check` and `openspec validate take-a-signed-out-account-out-of-the-pool --strict`. Verify each exits 0. {after: 1.1} {no-behavior: gate runs; no logic} {tokens: 8000} {tier: standard}
