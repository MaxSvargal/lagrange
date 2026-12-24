## 1. Revoke

- [ ] 1.1 Add `revoked_at` with its migration and `:revoke` under the `:invite` policy, exclude revoked rows from the pending reads and `Resendable`, add `:revoked` to `Refused` and `Acceptable`, and extend the arbiter (D1, D2); verify `accounts/FR-075/S1` to `S4` in `packages/lagrange_kernel/test/lagrange/accounts/invitation_revoke_test.exs`; oracle: an arbiter without the `revoked_at` clause lets S4's racing acceptance win after the revoke and S4 fails.

## 2. The grant's invitation

- [ ] 2.1 Pass the invitation id in `GrantMembership`'s context and add `Authority.invitation_id/1` (D3); verify `accounts/FR-076/S1` and `S2` in `packages/lagrange_kernel/test/lagrange/accounts/grant_invitation_test.exs`; oracle: a reader that falls back to looking the invitation up by address answers for S2's creation grant and S2 fails. {tier: standard}

## 3. Withdrawal guard

- [ ] 3.1 Add the optional `withdrawing/2` callback and a change on `:withdraw` that asks it inside the transaction for a person actor (D4); verify `accounts/FR-077/S1`, `S2` and `S3` in `packages/lagrange_kernel/test/lagrange/accounts/withdrawal_guard_test.exs`; oracle: asking the guard in a `before_transaction` hook lets S1's two concurrent withdrawals both pass and S1 fails.

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix openspec.check` and `openspec validate let-a-product-revoke-invitations-and-guard-withdrawals --strict`.
