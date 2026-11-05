## 1. Declaration

- [x] 1.1 Add the `sign_in` section (`methods`, `registration`) to `Lagrange.Product.Dsl`, with defaults equal to today and Spark option types in place of a verifier; verify `accounts/FR-059/S2`; oracle: a product with no section passes every existing accounts test.
  Fault-injection: `Lagrange.Accounts.SignIn`'s default list leaves out the passkey and the magic link.
  Caught-by: sign_in_declaration_test.exs "a product with no sign-in section keeps every method and open registration".
- [x] 1.2 Leave unlisted methods' routes out of the router and refuse their actions; verify `accounts/FR-059/S1` and `S3`; oracle: listing only `:password` makes the passkey route answer as an unknown path.
  Fault-injection: `MethodGate` lets the passkey routes through; then `RefuseUnlistedMethod` removed from `:sign_in_with_passkey`; then `RegistrationOpen` removed.
  Caught-by: sign_in_methods_test.exs "an unlisted passkey cannot start a session, by route or by action" (first two), "closed registration hides the page and still admits an invited person" (third).

## 2. Policy

- [x] 2.1 Add `admit/2`, `judge_password/2` and `idle_after/1` to `Lagrange.Accounts.Authority` as optional callbacks and ask `admit/2` in `Lagrange.Accounts.Binding.bind/2`, skipping the operator bypass; verify `accounts/FR-060/S1` and `S2`.
  `judge_password/2` lands with 2.3, which asks it; `idle_after/1` with 3.1.
  Fault-injection: `Binding.verify/2` binds a member without asking `admit/2`; then the operator clause asks operators too; then a raising `admit/2` reads as `:admit`.
  Caught-by: sign_in_policy_test.exs "a closed organization refuses a member and admits an operator" (first two), "a raising authority refuses the binding" (third).
- [x] 2.2 End sessions bound to an organization the policy refuses, through the `accounts/FR-053` path; verify `accounts/FR-060/S3`.
  Fault-injection: the refusal keeps the session bound; then the flash drops the authority's message; then the bind page drops it; then the reset link is hidden; then a non-member takes the product's path.
  Caught-by: sign_in_closure_test.exs "closing ends a bound session" (first two), "a closed organization shows its message to a member who binds" (third), "an aged password is offered a new one before the binding completes" (fourth), "a person of another organization gets the platform's refusal, not the product's" (fifth).
- [x] 2.3 Judge new passwords per organization on registration, reset and change; verify `accounts/FR-061/S1`; oracle: the old password still signs in after a refusal.
  Registration is judged by no organization: the person belongs to none yet (design.md).
  Fault-injection: the change no longer judges; then the reset no longer judges; then every organization judges, the person's or not; then only the first organization judges.
  Caught-by: sign_in_password_policy_test.exs "a password one organization refuses is not set" (first, fourth), "a reset is judged by the same organizations" (second), "another organization's rule does not reach a person outside it" (third).

## 3. Sessions

- [x] 3.1 Record the person's last request on the session and end it past `idle_after/1` in the session plug and LiveView mount; verify `accounts/FR-062/S1` and `S2`; oracle: a heartbeat-only LiveView ends after the limit.
  Fault-injection: `BindOrganization` no longer asks `BoundSessions.seen`; then it forgets the page; then the idle check never trips; then a live event is not counted.
  Caught-by: idle_session_test.exs "an idle session ends and returns after sign-in" (first, second, third), "a request inside the limit keeps the session" (first), "a heartbeat does not keep a session alive" (third), "an event the person sends keeps the session" (fourth).
- [ ] 3.2 Emit `[:lagrange, :accounts, :binding, :ended]` with its reason from `Lagrange.Accounts.Telemetry`; verify `accounts/FR-063/S1`.
  Deferred: needs the server-side sessions resource, through 3.1: `accounts/FR-063/S1` ends a binding for idleness. The event is already emitted for a sign-out, a switch and a product refusal.
  Fault-injection: the sign-out emits no end; then the switch names the organization it moves to; then the product refusal emits no end; then a non-member's refusal emits one.
  Caught-by: binding_journal_test.exs "a sign-out ends the binding", "a switch ends the binding it leaves", "a product refusal ends the binding", "a person of another organization ends no binding there".

## 4. Account rules a product relies on

- [x] 4.1 Key the existing single refusal (`LagrangeWeb.Auth.Refusal.incorrect/0`) with a test that compares the unknown-address and wrong-password answers; verify `accounts/FR-064/S1`; oracle: a refusal that names the unknown address fails the test.
  Fault-injection: an unknown address is told "No account uses that address."; then an unknown address gets another status.
  Caught-by: sign_in_refusal_test.exs "an unknown address and a wrong password answer alike" (both).
- [ ] 4.2 Make `change_password` end the person's other sessions and keep the caller's, instead of `log_out_everywhere`; verify `accounts/FR-065/S1` and `S2`; oracle: today's action, which ends the caller's session too, fails S1.
  Deferred: needs the server-side sessions resource, to tell the caller's session from the others; today `log_out_everywhere` revokes every token with no notion of the caller's, and no web page changes a password yet.
- [x] 4.3 Record the last request on each bound session; add the list and end actions scoped to the organization, with the access model deciding who manages; close the ended session's live pages through the `accounts/FR-053` path; verify `accounts/FR-066/S1`..`S3`; oracle: a list filtered by person instead of by binding shows P's O2 session and fails S3.
  Fault-injection: a member reads every member's session; then the read drops its organization check; then the end tells no live page.
  Caught-by: bound_sessions_test.exs (kernel) "a member sees only their own sessions" (first, second); bound_sessions_test.exs (web) "a manager ends a member's session" (third).

## 5. Gates

- [x] 5.1 Run `mix precommit` and `openspec validate let-a-product-rule-its-members-sign-in --strict`.
  Both pass after merging main. The kernel suite has one failure from main, not this change: wiring_test.exs "an app reaching the kernel through another package calls framework_root/0" names the deleted `lagrange_platform` package.
