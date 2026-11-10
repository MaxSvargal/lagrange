## Why

Seven reports from the Axonn boards land on the kit's identity surfaces. The owner's comments are binding.

- **BUG-060** (`axonn/slava-ux-mvp`, High). Signing in to an address that was never confirmed mails a new link at once. Owner (translated): "Activate accounts only after confirmation. On a sign-in attempt, show a matching message." Brief: the account stays pending until the link is followed; following it activates and signs in; expired pending registrations are removed automatically; a sign-in before confirmation shows a clear message and sends nothing; a resend is its own button with a cooldown and a server-side limit; no enumeration or isolation regression.
- **BUG-076** (`axonn/slava-ux-mvp`). The sign-up and sign-in password fields have no show/hide control.
- **BUG-075** (`axonn/slava-ux-mvp`). After confirming and landing, a person should be offered a passkey through the browser's own WebAuthn prompt, with no dialog of ours.
- **BUG-059** (`axonn/slava-ux-mvp`). The signed-out landing page needs a language dropdown before "Pricing". Owner (translated): "Add a real language dropdown (NOT RU / EN) before Pricing in the header". The dropdown is the product's; the kit must honour a visitor's choice.
- **BUG-068** (`axonn/slava-ux-mvp`). "Back to studio" on the passkeys page goes to an empty studio instead of the chat the person came from.
- **BUG-107** (`axonn/yura`). The sign-in, sign-up and reset buttons read English on a Russian page ("Send reset instructions", "Create account", "Sign in").
- **BUG-105** (`axonn/yura`). "You are now signed in" and the organization picker ("Choose an organization", "Create an organization", "Name", "Create organization") read English on a Russian page.

## What Changes

- An unconfirmed sign-in with the right password stops mailing a link. It answers with the waiting surface, which says the address must be confirmed. A resend is a separate request, limited per address and per client, answering the same for any address.
- A maintenance job removes accounts that never confirmed, have no membership and hold no live confirmation link.
- The identity buttons, the sign-in and confirmation flashes, the organization picker and its refusals go through the kit's gettext domain, with Russian.
- The password fields of the identity forms get a show/hide button.
- Confirming an address arms the passkey offer in a native mode: on the first page that carries the offer, a supported browser opens its own passkey prompt; a cancel or failure ends the offer silently.
- `LagrangeWeb.Plugs.Locale` takes `?locale=<code>` from a visitor and keeps it for the session. A signed-in person's stored language still wins. A first confirmation adopts the visitor's choice before the header.
- The passkeys page takes `return_to`, a studio address only, for its back link.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `accounts`: FR-025 changes S6; FR-083 and FR-084 are added.
- `web-shell`: FR-435..FR-439 are added.

## Impact

- `packages/lagrange_kernel`: `Lagrange.Accounts.User` gets `:discard_unconfirmed`; new `Lagrange.Accounts.Workers.ExpiredRegistrationWorker`; `Lagrange.Accounts.crontab/0`.
- `packages/lagrange_web_kit`: `AuthController`, `Auth.IdentityForm`, `Auth.ResetForm`, `Auth.Throttle`, `AuthOverrides`, `FrontDoorAuthOverrides`, `OrganizationHTML`, `Live.PasskeyOffer`, `Plugs.TakePasskeyOffer`, `Live.PasskeysLive`, `Plugs.Locale`, `js/passkey/offer.js`, the ru `.po`.
- Products: a product's waiting surface may add a resend button that calls `LagrangeWeb.Auth.IdentityForm.resend_confirmation/2`.

## Non-Goals

- No separate pending-registration resource: the unconfirmed `User` row is the pending registration (design D1).
- No product wording or product layout: the landing dropdown and the waiting screen are Axonn's.
- No distributed rate limiting: the throttle stays per node.

## Assumptions

- AshAuthentication's default confirmation token lifetime (3 days) stands.

## Consumers

- `packages/lagrange_web_kit/lib/lagrange_web/auth/identity_form.ex`: Axonn's front door and studio account menu.
- Reelsberry gets the same kit surfaces with no change of its own.
- Cost: a registration left unconfirmed is discarded after its lifetime, and a product's crontab must include `Lagrange.Accounts.crontab/0`.
- Escape hatch: none needed; the kit's surfaces carry the words and a product overrides them through `AuthOverrides`.
