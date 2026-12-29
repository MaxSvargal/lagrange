## 1. BUG-060: activation only after confirmation

- [x] 1.1 Stop mailing on an unconfirmed sign-in in `IdentityForm.submit/3` and `AuthController.failure/3`; verify `accounts/FR-025/S6`; oracle: a sign-in that still mails increments the `IdentityMail` jobs for the address.
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/controllers/auth_controller.ex -- an unconfirmed sign-in mails a confirmation link
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/auth/unconfirmed_sign_in_test.exs -- "the right password for an unconfirmed address waits, starts no session and mails nothing"
- [x] 1.2 Add `Throttle` tier `:resend` and `IdentityForm.resend_confirmation/2` (D2); verify `accounts/FR-083/S1` and `S2`; oracle: an address with no account returns the same `:ok`.
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/auth/identity_form.ex -- `resend_confirmation/2` skips the resend throttle
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/auth/unconfirmed_sign_in_test.exs -- "a second request inside a minute is refused with a wait and mails nothing"
- [x] 1.3 Add `User` `:abandoned_registrations` and `:discard_unconfirmed`, `Workers.ExpiredRegistrationWorker` and its crontab entry (D3); verify `accounts/FR-084/S1` and `S2`; oracle: a worker without the confirmed filter removes the year-old confirmed account in S2.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/user.ex -- the unconfirmed filter and the destroy validation removed
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/expired_registration_worker_test.exs -- "a confirmed account of a year and an unconfirmed one of an hour both stay"

## 2. BUG-107 and BUG-105: words

- [x] 2.1 Mark override button text with `gettext_noop` and translate at render in `IdentityForm` and `ResetForm` (D4); verify `web-shell/FR-435/S1`.
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/auth/identity_form.ex -- button text not translated at render
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/auth/identity_words_test.exs -- "the sign-in, registration and reset buttons read in Russian"
- [x] 2.2 Wrap `AuthController` flashes and the organization picker templates and messages in gettext. The picker left the kit in `take-the-organization-pages-into-the-product`, which dropped `web-shell/FR-435/S2`.
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/controllers/auth_controller.ex:341 -- the sign-out flash without gettext
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/auth/identity_words_test.exs:114 -- "a sign-out says so in Russian"
- [x] 2.3 Add the Russian of every new msgid to `priv/gettext/ru/LC_MESSAGES/default.po`.
  Fault-injection: packages/lagrange_web_kit/priv/gettext/ru/LC_MESSAGES/default.po -- the Russian of `Sign in` emptied
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/auth/identity_words_test.exs -- "the sign-in, registration and reset buttons read in Russian"

## 3. BUG-076: password toggle

- [x] 3.1 Add the `:password_adornment` slot to the password inputs of `IdentityForm` (D8); the button is Axonn's; verify `web-shell/FR-436/S1`.
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/auth/identity_form.ex -- the password adornment slot not rendered
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/auth/identity_words_test.exs -- "the password adornment renders once per password input, given its id, never for the email"

## 4. BUG-075: native passkey offer

- [x] 4.1 Arm the offer in native mode after confirmation and render only the hook (D5); verify `web-shell/FR-437/S1`; oracle: the notice text appears when the mode is ignored.
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/live/passkey_offer.ex -- the native mode dropped from the offer
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/live/passkey_offer_test.exs -- "the first page after a confirmation carries the hook in native mode and no visible notice"

## 5. BUG-059: visitor's language

- [x] 5.1 Honour `?locale=` for a visitor and adopt the choice on first confirmation (D6); verify `web-shell/FR-438/S1`.
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/plugs/locale.ex -- a visitor's `?locale=` choice ignored
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/plugs/locale_test.exs -- "a visitor whose browser asks for English opens /?locale=ru and then / in Russian"

## 6. BUG-068: passkeys back link

- [x] 6.1 `PasskeysLive` back link from `return_to` (D7); verify `web-shell/FR-439/S1` and `S2`.
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/live/passkeys_live.ex -- the back link ignores `return_to`
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/live/passkeys_live_test.exs -- "the back link is the chat the page was opened from"

## 7. Gates

- [x] 7.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix openspec.check` and `openspec validate settle-the-identity-surfaces --strict`.
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
