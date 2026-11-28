## Why

The operator's passkeys page and the person's passkeys page carry the same event flow twice:

- `packages/lagrange_admin_kit/lib/lagrange_admin_web/live/passkeys_live.ex:32-110` over `Lagrange.Operators`;
- `packages/lagrange_web_kit/lib/lagrange_web/live/passkeys_live.ex:50-132` over `Lagrange.Accounts`.

Both handle add, `passkey:created`, `passkey:failed`, `passkey:unsupported`, rename, remove, cancel and confirm, with the same assigns (`passkeys`, `status`, `can_add?`, `confirming`). They have drifted:

- a browser that refuses a ceremony tells the person why (`packages/lagrange_web_kit/lib/lagrange_web/live/passkeys_live.ex:134-143`), but tells the operator only "Try again, or use another device." (`packages/lagrange_admin_kit/lib/lagrange_admin_web/live/passkeys_live.ex:69-72`);
- only the operator's page names the last way in when a remove is refused (`packages/lagrange_admin_kit/lib/lagrange_admin_web/live/passkeys_live.ex:111-125`).

A fix made on one page does not reach the other.

The owner decided on 2026-11-28 that a failed passkey ceremony on the admin page names the browser's reason, as the person's own page does.

## What Changes

- `LagrangeWeb.Passkeys` in `lagrange_web_kit` holds the flow as plain functions: `mount/2` assigns the list and state, and `handle_event/4` takes the event, its params, the socket and a backend. It sets `:status` to an outcome, such as `{:added, name}`, `{:failed, browser_error}`, `:unavailable`, `{:renamed, name}`, `{:removed, name}` or `{:not_removed, error}`, never to words.
- `LagrangeWeb.Passkeys.Backend` is the behaviour each page's backend implements: `list/1`, `registration/2`, `register/3`, `rename/3` and `remove/2`.
- Each page keeps its markup, its ids, its words and its own `words/1` from outcome to text, and delegates its events. The operator's page keeps its step-up clauses ahead of the delegation, so `LagrangeAdminWeb.ScreenGuard` still retries through `socket.view.handle_event/3`. The person's page keeps `Drafts.clear` after a rename and its `return_to` back link.
- Section 2 gives the operator's page the browser's reason on a failed ceremony, as the person's page does.

## Non-Goals

- `LagrangeAdminWeb.EnrollLive`, whose ceremony enrols a new operator rather than adding a passkey.
- One colocated `.PasskeyCreate` hook for both pages. The script is already one file (`packages/lagrange_web_kit/assets/js/passkey/create.js`), and a hook in web_kit would put web_kit's colocated hooks into every admin bundle.
- `LagrangeWeb.Live.PasskeyOffer`, whose events and outcomes differ.

## Impact

- `packages/lagrange_web_kit/lib/lagrange_web/passkeys.ex` and `passkeys/backend.ex`: new.
- `packages/lagrange_web_kit/lib/lagrange_web/live/passkeys_live.ex` and `packages/lagrange_admin_kit/lib/lagrange_admin_web/live/passkeys_live.ex`: their events delegate.
- `packages/lagrange_web_kit/test/lagrange_web/live/passkeys_live_test.exs` and `packages/lagrange_admin_kit/test/lagrange_admin_web/live/passkeys_live_test.exs`.
- Builds on `settle-the-identity-surfaces`, which gives the person's page its `return_to` back link (`web-shell/FR-439`) and lands first.

## Consumers

- RESHER: serves both pages through `config/config.exs`. Its people see the same page; its operators see the browser's reason when a ceremony fails.
  Cost: none, no call change.
  Escape hatch: none needed.
- Axonn: the same pages, the same change.
  Cost: none.
  Escape hatch: none needed.
