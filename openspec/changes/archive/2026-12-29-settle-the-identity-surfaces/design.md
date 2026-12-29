## Context

The Axonn front door renders the kit's identity forms (`LagrangeWeb.Auth.IdentityForm`, `ResetForm`) and the kit's `AuthController`. An unconfirmed sign-in currently calls `Lagrange.Accounts.ConfirmationResend.resend/1` in two places (the socket path in `IdentityForm.submit/3` and the post path in `AuthController.failure/3`). The override modules hold English button text that never passes through gettext. The organization picker templates hold English text. The passkey offer is armed only by a password sign-in and always shows a notice.

## Goals / Non-Goals

Goals: the seven reports in the proposal, with the smallest change to each surface. Non-goals: in the proposal.

## Decisions

### D1. The unconfirmed `User` row is the pending registration

AshAuthentication already refuses a password sign-in until `confirmed_at` is set (`require_confirmed_with`), and following the link sets it and signs in. A separate pending-registration resource would duplicate the confirmation add-on and move the password hash between tables. The row stays; what was missing is the cleanup (D3) and the absence of a mail on sign-in (D2).

### D2. Resend is a request of its own, limited by `Throttle`

`IdentityForm.resend_confirmation(address, source)` checks a new `Throttle` tier `:resend` (address 1/min and 5/h, client 20/h) and, when admitted, mails a link to an unconfirmed account at that address. It answers `:ok` whether or not an account exists, and `{:error, message}` only for the throttle, so the answer reveals nothing the throttle does not already reveal for any address. The sign-in paths no longer mail.

### D3. The cleanup is a filtered bulk destroy

`:discard_unconfirmed` is a destroy action that validates `confirmed_at` is nil. The read `:abandoned_registrations` selects users unconfirmed for more than 30 days (owner, 2026-11-10) (the `User` row has no timestamp, so the age is the time in its UUIDv7 id: the filter is `id < cutoff`, where `cutoff` is the smallest v7 id of that instant), not an operator's account, with no membership and no confirmation token whose `expires_at` is in the future (the token's subject is `user?id=<id>`), and `ExpiredRegistrationWorker` destroys them one by one with `authorize?: false`; a row another table still references fails alone and is logged. It runs hourly from `Lagrange.Accounts.crontab/0`.

### D4. Translation at render, not in the override modules

The override modules mark their text with `gettext_noop`, and `IdentityForm`/`ResetForm` pass the override through `Gettext.gettext(LagrangeWeb.Gettext, text)`. A product override in its own words is translated only if the kit's catalogue has it; otherwise it renders as given.

### D5. Native passkey offer

`AuthController` stores `"offer_passkey" => "native"` after `{:confirm_new_user, :confirm}`. `TakePasskeyOffer` passes the value on; `PasskeyOffer.notice/1` renders only the hook element with `data-mode="native"` when the value is `"native"`. The hook, on mount in native mode, pushes `passkey_offer_add` when the browser can create a platform passkey, which opens the browser prompt; `created`, `failed` and `unsupported` end the offer without a flash. A browser that needs a user gesture refuses the call and the offer ends silently.

### D6. A visitor's choice is a session key

`LagrangeWeb.Plugs.Locale` reads `locale` from the query string when the code is in `Lagrange.Accounts.Locale.values/0` and stores it in session `"locale_choice"`. Order for a visitor: choice, then header. `AuthController.adopt_browser_locale/2` takes the same order.

### D7. `return_to` is a studio path or nothing

`PasskeysLive.handle_params/3` accepts a `return_to` whose `URI.parse/1` has no scheme and no host and whose path is `/workspace/studio`; anything else becomes `/workspace/studio`.

## Enforcement

Contract scenarios in `contract.yaml`. The ru catalogue is checked by the kit's gettext tests.

## Reuse record (Principle XI)

`Throttle` (tiers), `ConfirmationResend` (mailing), `Oban` cron via `Lagrange.Accounts.crontab/0`, the existing `PasskeyOffer` hook and `create.js`.

## Risks / Trade-offs

- Removing rows: a row referenced by a product table fails its destroy and stays; the job logs it.
- The throttle is per node.
- Safari may refuse a passkey prompt without a gesture; the offer then ends with no prompt.

## Migration Plan

No migration: a destroy action needs none.

### D8. Product UI stays in the product

The kit holds only what every product shares. The show-password button (BUG-076), the landing language menu (BUG-059), the resend button and the waiting wording (BUG-060) are Axonn's. The kit offers the generic parts: the `:password_adornment` slot, `?locale=`, `resend_confirmation/2` and the `pending_unconfirmed` session key. Words the kit already renders (its button labels, flashes and organization pages) are translated in the kit's catalogue.

## Open Questions

None.
