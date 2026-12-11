## 1. Key the stated rules

- [x] 1.1 Write the web-kit test for `accounts/FR-047/S1` with a product that declares its home as `/projects`, in `packages/lagrange_web_kit/test/lagrange_web/controllers/invitation_home_test.exs`; verify it passes; oracle: an acceptance that redirects to `/` instead of the declared home fails S1.
  Verify: `mix test test/lagrange_web/controllers/invitation_home_test.exs` in `packages/lagrange_web_kit` (not run in this lane: operator mode). The accept binds through the test product's picker route, which calls `LagrangeWeb.SessionBinding.enter/3` as a product's invitation page does.
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/session_binding.ex -- `enter/3` answers `"/"` in place of `Declaration.identity().home`
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/controllers/invitation_home_test.exs -- "an invitation in a second product lands on its home"
- [x] 1.2 Write the throttle tests for `accounts/FR-049/S1` to `S4` in `packages/lagrange_web_kit/test/lagrange_web/auth/throttle_test.exs`; verify they pass; oracle: with the pair tier's 5 a minute raised to 6, S1's sixth attempt is tried and S1 fails; trusting `x-forwarded-for` from any peer fails S4.
  Verify: `mix test test/lagrange_web/auth/throttle_test.exs` in `packages/lagrange_web_kit` (not run in this lane: operator mode).
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/auth/throttle.ex -- the pair tier `{:pair, @minute, 5}` raised to 6; `loopback?/1` true for every peer
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/auth/throttle_test.exs -- "the sixth sign-in a minute from one client is held back"; "a forwarded address is believed only from the front proxy"
- [x] 1.3 Write `accounts/FR-050/S1` and `S2` in `packages/lagrange_web_kit/test/lagrange_web/auth/bind_refusal_test.exs`; verify they pass; oracle: a binding that falls back to the person's first organization on refusal fails S1.
  Verify: `mix test test/lagrange_web/auth/bind_refusal_test.exs` in `packages/lagrange_web_kit` (not run in this lane: operator mode). S1 takes both request paths, the picker's bind and a forged session through `BindOrganization`; S2 remounts the bound page after the withdrawal, as a reconnect does.
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/session_binding.ex -- on `{:error, _}` `enter/3` binds `Binding.resolve_default/1`'s organization instead
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/auth/bind_refusal_test.exs -- "a hand-constructed request naming a non-membered organization is refused"
- [x] 1.4 Write `accounts/FR-052/S1` and `S2` in `packages/lagrange_web_kit/test/lagrange_web/auth/switch_isolation_test.exs`; verify they pass; oracle: a scope that keeps the previous tenant after a switch serves S1's record.
  Verify: `mix test test/lagrange_web/auth/switch_isolation_test.exs` in `packages/lagrange_web_kit` (not run in this lane: operator mode). The project is the platform's test-only tenant resource `Lagrange.Platform.TestSupport.TenantNote`; the switch goes through the test product's picker route.
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/session_binding.ex -- `enter/3` keeps the session's previous `"tenant_id"` on a switch
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/auth/switch_isolation_test.exs -- "the old organization's project is not reachable by its identifier"
- [x] 1.5 Write `accounts/FR-053/S1` to `S4` in `packages/lagrange_web_kit/test/lagrange_web/live/membership_halt_test.exs`, reusing the broadcast `membership_test.exs` asserts; verify they pass; oracle: a hook that ignores `:membership_withdrawn` keeps S1's page open past five seconds.
  Verify: `mix test test/lagrange_web/live/membership_halt_test.exs` in `packages/lagrange_web_kit` (not run in this lane: operator mode). Each withdrawal first asserts the `{:membership_withdrawn, user_id, tenant_id}` broadcast, as `membership_test.exs` does; S3 tells the reasons apart by where each page is sent, the picker for a withdrawal and `/` for a suspension.
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/live/membership_hook.ex -- `handle_membership/2` answers `{:cont, socket}` for `:membership_withdrawn`
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/live/membership_halt_test.exs -- "a withdrawal stops the open session"

## 2. State the tested rules

- [x] 2.1 Key `invitation_test.exs`'s existing-account test as `accounts/FR-078/S1` and write `S2` for `{:error, :already_member}` in `packages/lagrange_kernel/test/lagrange/accounts/invite_member_test.exs`; verify both pass; oracle: an invite that skips the membership check writes S2's invitation.
  Verify: `mix test test/lagrange/accounts/invitation_test.exs test/lagrange/accounts/invite_member_test.exs` in `packages/lagrange_kernel` (not run in this lane: operator mode).
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/organization.ex -- `refuse_if_member/2` dropped from `invite_member/2`
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/invite_member_test.exs -- "an address that belongs to a member is refused and nothing is mailed"
- [x] 2.2 Key `password_reset_test.exs`'s unregistered and registered tests as `accounts/FR-079/S1` and `S2`; verify they pass; oracle: a request that mails an unregistered address fails S1.
  Verify: `mix test test/lagrange/accounts/password_reset_test.exs` in `packages/lagrange_kernel` (not run in this lane: operator mode).
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/password_reset.ex -- the job mails an address with no account
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/password_reset_test.exs -- "🔒 an unregistered address gets the same answer and no mail"
- [x] 2.3 Key or write `accounts/FR-080/S1` and `S2` in `packages/lagrange_kernel/test/lagrange/accounts/password_reset_link_test.exs`; verify they pass; oracle: a reset that does not revoke its token lets S1's second use set a password.
  Verify: `mix test test/lagrange/accounts/password_reset_link_test.exs` in `packages/lagrange_kernel` (not run in this lane: operator mode). No existing test proved either scenario, so both are written.
  Fault-injection: AshAuthentication.Strategy.Password.Actions.reset/3 -- the `TokenResource.revoke/3` after-action dropped
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/password_reset_link_test.exs -- "a used link is refused the second time"
- [x] 2.4 Write `accounts/FR-081/S1` in `packages/lagrange_kernel/test/lagrange/accounts/invitation_mail_escape_test.exs`; verify it passes; oracle: dropping `MailLayout.escape` around the organization's name puts S1's tag into the body.
  Verify: `mix test test/lagrange/accounts/invitation_mail_escape_test.exs` in `packages/lagrange_kernel` (not run in this lane: operator mode). The mail names the inviter by address (`Invitation.Summary`), so the test seeds the inviter's address as `<img src=x>`.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/invitation/senders/send_invitation_email.ex -- `MailLayout.escape/1` dropped around the organization's name
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/invitation_mail_escape_test.exs -- "markup in the organization's and the inviter's names is escaped"
  Decision (orchestrator, FR-081 option (a)): the mail keeps showing the inviter by email address; the test seeds that address with the markup string, and the spec text stays as written.

## 3. The product's per-address limit

- [x] 3.1 Add `address_limit` to the `sign_in` section with its bounds and read it in the throttle (D3); verify `accounts/FR-082/S1`, `S2` and `S3` in `packages/lagrange_web_kit/test/lagrange_web/auth/throttle_address_limit_test.exs`; oracle: a throttle that ignores the declaration tries S1's sixth attempt from a sixth client and S1 fails.
  Verify: `mix test test/lagrange_web/auth/throttle_address_limit_test.exs` in `packages/lagrange_web_kit` (not run in this lane: operator mode). The same file holds the declaration test: `minutes: 120` raises `Spark.Error.DslError` when the product compiles.
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/auth/throttle.ex -- `tiers(:sign_in)` returns `@tiers.sign_in` and ignores the declaration
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/auth/throttle_address_limit_test.exs -- "the declared limit holds the sixth client back within fifteen minutes"

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix openspec.check` and `openspec validate key-the-account-rules-products-rely-on --strict`. {no-behavior: gate runs; no logic}
  Verify: `openspec validate key-the-account-rules-products-rely-on --strict` is valid; `mix precommit` and `mix openspec.check` run on the lane head lg151-1211 before hand-back.
