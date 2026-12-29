## Why

A generated application cannot send mail or a text today. Axonn's draft
`send-mail-and-texts-from-generated-apps`
(`axonn@cab56c288:openspec/changes/send-mail-and-texts-from-generated-apps/proposal.md:3`) lets a person add a `mail` and
an `sms` integration to a project, and it waits on the platform for
three things: a way for the application to submit mail that the platform
counts, holds and reports; a stub for texts that records each one and
sends nothing until a real provider is connected; and a sender identity
the product supplies per project.

The host side exists or is approved. `send-mail-through-a-host-mail-relay`
(approved) runs Postfix with OpenDKIM on loopback with one login per
product domain (`deployment/FR-364`), `send-mail-through-a-smarthost-with-a-login`
(approved) lets that relay log in upstream (`deployment/FR-368`), and
`send-organization-mail-through-its-own-smtp-connection` (approved) gives
the kernel an SMTP provider for the `:mail` direction and the masked
exchange log (`platform/FR-306` to `platform/FR-310`). None of them lets
a tenant's application submit mail, and none counts or holds it per
project. This change builds the application side on top of them and
adds nothing to the relay but one more login.

## What Changes

- **A submission gate per host (`sandbox/FR-1565`).** `lagrange_hosting`
  runs an SMTP submission listener (gen_smtp server) on the sandbox
  network. Each project gets a login. An environment receives the
  standard names `SMTP_HOST`, `SMTP_PORT`, `SMTP_USERNAME`,
  `SMTP_PASSWORD`, plus `MAIL_FROM` and `MAIL_REPLY_TO`, so Swoosh's SMTP
  adapter works with no platform code in the application. The gate
  forwards each accepted message to the host relay through the relay
  adapter of `accounts/FR-085`.
- **Held, never refused, over the month's cap (`sandbox/FR-1566`).** The
  gate counts messages per project per calendar month against
  `MAIL_MONTHLY_MESSAGES` (default from the product's plan). A message
  over the cap is accepted from the application and held; it leaves when
  the month turns or the cap is raised, and expires after 7 days held.
  Each message gets one outcome row: `sent`, `held`, `refused`, `expired`
  or `failed`, with the relay's reason, readable by the product.
- **The sender comes from the product (`sandbox/FR-1567`).** The hosting
  extension gains an optional `mail_sender/1` callback that returns the
  project's display name, sending address and reply-to. With none, the
  sender is the project's name at the platform's application mail domain,
  and the reply-to is the owner's address.
- **`mail` and `sms` catalog items with an SMS stub (`platform/FR-344`).**
  `lagrange_hosting/priv/items/mail` and `.../sms` declare `kind:
  integration` items, so a product's catalog lists `mail` and `sms`. The
  `sms` item delivers `SMS_URL` and `SMS_TOKEN`. A text posted there is
  recorded with outcome `not_sent` and the reason "no SMS provider is
  connected", and nothing leaves the platform. When the project's
  organization connects an `:sms` provider, the same endpoint delivers
  through it.

## Non-Goals

- The studio cards, their wording and translations: Axonn's change.
- A real SMS provider: the kernel's `:sms` direction and a connection
  supply it later; the endpoint does not change.
- Inbound mail, bounces into the application, and a project's own
  sending domain with its own DKIM key.
- Any change to the relay role beyond one login for the gate.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: `sandbox/FR-1565`, `sandbox/FR-1566`, `sandbox/FR-1567`.
- `platform`: `platform/FR-344`.

## Consumers

- Axonn: `openspec/changes/send-mail-and-texts-from-generated-apps/proposal.md` reads the outcome
  rows for its cards, implements `mail_sender/1`, and adds swoosh and
  gen_smtp to its sandbox prewarm. It cites `sandbox/FR-347` and
  `sandbox/FR-348` for this; in Lagrange those ids belong to
  `wake-sleeping-sites-on-their-requests`, so Axonn renumbers to the ids
  above.
- Reelsberry: none until it offers mail to its tenants.

Cost: one SMTP listener, one outcome table, one endpoint, two item
declarations, one optional callback.
Escape hatch: a host without `lagrange_mail: true` delivers no SMTP
names and the `mail` item says "mail is not set up on this host"; a
product that never lists the items sees nothing.

## Impact

- `lagrange_hosting`: `Lagrange.Hosting.Mail.Gate` (listener),
  `Lagrange.Hosting.Mail.Outcome` (resource), `Lagrange.Hosting.Sms`
  (endpoint), `Lagrange.Hosting.Extension` (`mail_sender/1`),
  `MaterializedApp` and `Credentials` (the names), `priv/items/mail`,
  `priv/items/sms`.
- `lagrange_host`: the `mail` role gains one login for the gate.
- Dependencies: `gen_smtp` in `lagrange_hosting` (Swoosh already brings
  it to the kernel).

## Evidence

Read on Lagrange 46282fbd4c and Axonn `axonn-specs-1203`, 2026-12-03.

| What | Where |
|---|---|
| Axonn asks for `mail` and `sms` items, held mail, a sender callback, SMTP_* names, MAIL_MONTHLY_MESSAGES | Axonn `openspec/changes/send-mail-and-texts-from-generated-apps/proposal.md`, `tasks.md` |
| Axonn cites `sandbox/FR-347`/`FR-348` for mail | same change, `specs/` |
| Those ids are taken in Lagrange | `openspec/changes/wake-sleeping-sites-on-their-requests/specs/hosting/spec.md` |
| Relay: loopback, one login per product domain | `openspec/changes/send-mail-through-a-host-mail-relay/proposal.md` |
| Relay adapter verdicts | `accounts/FR-085`, same change |
| Kernel `:sms` direction and stub provider | `packages/lagrange_kernel/lib/lagrange/integrations/directions/sms.ex:1`, `packages/lagrange_kernel/lib/lagrange/integrations/providers/stub.ex:1` |
| Masked exchange log | `packages/lagrange_kernel/lib/lagrange/integrations/exchange_log.ex:1` |
| Catalog items are `priv/item.yaml` with `kind: integration` | `packages/lagrange_payments/priv/item.yaml:1`, `packages/lagrange_ai/priv/items/chat/item.yaml` |
| Environment names an application reads | `packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex:276`, `packages/lagrange_hosting/lib/lagrange/hosting/ai_token.ex:51` |
| The relay adapter is not on main yet | `git grep Mailer.Relay -- packages` finds no module |
