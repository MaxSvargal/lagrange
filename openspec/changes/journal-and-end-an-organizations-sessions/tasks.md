## 1. Client and session id

- [x] 1.1 Add `client_address` and `user_agent` to `BoundSession` with their migration, accept them on `:record`, and pass them from the web kit's tenant session bind (D1); verify `accounts/FR-072/S1` in `packages/lagrange_kernel/test/lagrange/accounts/bound_session_journal_test.exs`; oracle: a bind that records the address of the last proxy instead of the client fails S1, which binds behind a trusted proxy.
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/tenant_session.ex -- the bind records `conn.remote_ip`, the last proxy, instead of the trusted-proxy client address
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/tenant_session_client_test.exs:16 -- "a bind behind the trusted proxy records the client's address and user agent" (S1 at the web edge; the kernel half is bound_session_journal_test.exs:77)
- [x] 1.2 Emit `[:binding, :established]` from `BoundSessions.bound` with `session_id`, for a first binding and the organization a switch enters, add `session_id` to `[:binding, :ended]`, and remove the controller's own `:established` (D2, D3); verify `accounts/FR-072/S2` and `S3` in the same file; oracle: with `:established` still emitted only by the controller, S3's switch produces no start in the organization entered.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/bound_sessions.ex -- `bound/5` records the row but emits no `:established`, as when only the controller emitted it
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/bound_session_journal_test.exs:125 -- "a switch starts a session in the organization entered"; bound_session_journal_test.exs:98 -- "a journal pairs a start with its end"

## 2. Withdrawal

- [x] 2.1 Add `:membership_withdrawn` to the ended reasons and drop the person's rows in the organization after `:withdraw`, emitting an end for each (D4); verify `accounts/FR-073/S1` and `S2` in `packages/lagrange_kernel/test/lagrange/accounts/withdrawal_sessions_test.exs`; oracle: dropping by `user_id` without the tenant removes S2's session in the other organization and S2 fails.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/bound_sessions.ex -- `withdrawn/2` reads `:of_user_everywhere` by `user_id` without the tenant
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/withdrawal_sessions_test.exs:116 -- "another organization's session"

## 3. Product-driven ending and the live list

- [x] 3.1 Add `BoundSessions.end_refused/1` over `Binding`'s admission path (D5); verify `accounts/FR-074/S1` in `packages/lagrange_kernel/test/lagrange/accounts/end_refused_test.exs`; oracle: a version that ends every session on `:change_password` too ends S1's held session and S1 fails.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/bound_sessions.ex -- `end_refused/1` also ends sessions answered `:password_change_required`
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/end_refused_test.exs:66 -- "a changed rule reaches open sessions"
- [x] 3.2 Filter idle rows in `LiveOnly` with the test `seen/4` uses (D6); verify `accounts/FR-074/S2` in the same file; oracle: with the filter removed, S2 lists the idle session.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/bound_session/preparations/live_only.ex -- the idle filter (`awake/1`) removed
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/end_refused_test.exs:110 -- "an idle session is not listed"

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix openspec.check` and `openspec validate journal-and-end-an-organizations-sessions --strict`. {no-behavior: gate runs; no logic}
  Verify: `openspec validate journal-and-end-an-organizations-sessions --strict` is valid; `mix precommit` and `mix openspec.check` run on the lane head lg151-1211 before hand-back.
