## 1. BUG-060: activation only after confirmation

- [x] 1.1 Stop mailing on an unconfirmed sign-in in `IdentityForm.submit/3` and `AuthController.failure/3`; verify `accounts/FR-025/S6`; oracle: a sign-in that still mails increments the `IdentityMail` jobs for the address.
- [x] 1.2 Add `Throttle` tier `:resend` and `IdentityForm.resend_confirmation/2` (D2); verify `accounts/FR-083/S1` and `S2`; oracle: an address with no account returns the same `:ok`.
- [x] 1.3 Add `User` `:abandoned_registrations` and `:discard_unconfirmed`, `Workers.ExpiredRegistrationWorker` and its crontab entry (D3); verify `accounts/FR-084/S1` and `S2`; oracle: a worker without the confirmed filter removes the year-old confirmed account in S2.

## 2. BUG-107 and BUG-105: words

- [x] 2.1 Mark override button text with `gettext_noop` and translate at render in `IdentityForm` and `ResetForm` (D4); verify `web-shell/FR-435/S1`.
- [x] 2.2 Wrap `AuthController` flashes and the organization picker templates and messages in gettext; verify `web-shell/FR-435/S2`.
- [x] 2.3 Add the Russian of every new msgid to `priv/gettext/ru/LC_MESSAGES/default.po`.

## 3. BUG-076: password toggle

- [x] 3.1 Add the `:password_adornment` slot to the password inputs of `IdentityForm` (D8); the button is Axonn's; verify `web-shell/FR-436/S1`.

## 4. BUG-075: native passkey offer

- [x] 4.1 Arm the offer in native mode after confirmation and render only the hook (D5); verify `web-shell/FR-437/S1`; oracle: the notice text appears when the mode is ignored.

## 5. BUG-059: visitor's language

- [x] 5.1 Honour `?locale=` for a visitor and adopt the choice on first confirmation (D6); verify `web-shell/FR-438/S1`.

## 6. BUG-068: passkeys back link

- [x] 6.1 `PasskeysLive` back link from `return_to` (D7); verify `web-shell/FR-439/S1` and `S2`.

## 7. Gates

- [ ] 7.1 Run `mix precommit`, `mix openspec.check` and `openspec validate settle-the-identity-surfaces --strict`. @blocked(the lane may not run git or gates in this worktree; the contract tests named in `contract.yaml` are not written yet. Recommendation: the orchestrator writes them at review, then runs the gates. Code done; checked from Axonn by compile with --warnings-as-errors, the touched Axonn tests and a scratch test of the worker query, resend, `?locale=`, ru buttons and `studio_path/1`.)
