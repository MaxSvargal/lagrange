## 1. Client and session id

- [ ] 1.1 Add `client_address` and `user_agent` to `BoundSession` with their migration, accept them on `:record`, and pass them from the web kit's tenant session bind (D1); verify `accounts/FR-072/S1` in `packages/lagrange_kernel/test/lagrange/accounts/bound_session_journal_test.exs`; oracle: a bind that records the address of the last proxy instead of the client fails S1, which binds behind a trusted proxy.
- [ ] 1.2 Emit `[:binding, :established]` from `BoundSessions.bound` with `session_id`, for a first binding and the organization a switch enters, add `session_id` to `[:binding, :ended]`, and remove the controller's own `:established` (D2, D3); verify `accounts/FR-072/S2` and `S3` in the same file; oracle: with `:established` still emitted only by the controller, S3's switch produces no start in the organization entered.

## 2. Withdrawal

- [ ] 2.1 Add `:membership_withdrawn` to the ended reasons and drop the person's rows in the organization after `:withdraw`, emitting an end for each (D4); verify `accounts/FR-073/S1` and `S2` in `packages/lagrange_kernel/test/lagrange/accounts/withdrawal_sessions_test.exs`; oracle: dropping by `user_id` without the tenant removes S2's session in the other organization and S2 fails.

## 3. Product-driven ending and the live list

- [ ] 3.1 Add `BoundSessions.end_refused/1` over `Binding`'s admission path (D5); verify `accounts/FR-074/S1` in `packages/lagrange_kernel/test/lagrange/accounts/end_refused_test.exs`; oracle: a version that ends every session on `:change_password` too ends S1's held session and S1 fails.
- [ ] 3.2 Filter idle rows in `LiveOnly` with the test `seen/4` uses (D6); verify `accounts/FR-074/S2` in the same file; oracle: with the filter removed, S2 lists the idle session.

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix openspec.check` and `openspec validate journal-and-end-an-organizations-sessions --strict`.
