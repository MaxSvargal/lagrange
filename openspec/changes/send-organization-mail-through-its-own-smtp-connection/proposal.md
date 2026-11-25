## Why

An organization wants its invoices and notices to come from its own
address, through its own mail server, so replies reach it and its domain
reputation is its own. Today every mail leaves through the platform's
`Lagrange.Mailer` with the address of `Lagrange.Mailer.Identity`. The
email channel cannot tell whose notification it sends: it passes the
adapter only an action (`packages/lagrange_kernel/lib/lagrange/accounts/notification/channel.ex:102-107`).
`connect-an-organization-to-outside-providers` gives the kernel `:mail`
direction and connections with encrypted credentials, but no provider that
speaks SMTP. RESHER change 08 (SCR-003, design "SMTP") wrote one; by the
owner's rule it belongs to the platform, while preset settings for named
mail services stay product data.

## What Changes

- **An SMTP provider.** `Lagrange.Integrations.Providers.Smtp`, for the
  `:mail` direction: settings relay, port, TLS mode (`:ssl` or
  `:starttls`), user name, from address and from name; the password is a
  declared secret encrypted at rest. `check/1` connects, starts TLS and
  logs in without sending. TLS always verifies the server's certificate
  and name. A relay that resolves to a private or loopback address is
  refused, as `Lagrange.Http.Destination` refuses such URLs.
- **SMTP answers in the provider's terms.** 250 accepts; 535 and 530 need
  a person (wrong login); other 5xx refuse the message; 4xx, a dropped
  connection and a timeout are transient.
- **Each exchange logged, masked.** Server, port, TLS mode, from, number of
  recipients, size and the server's reply line go to the exchange log; no
  password, no base64 login.
- **Notifications by the organization's mail.** A kernel email channel
  adapter, `Lagrange.Integrations.Channels.Mail`, sends a notification for
  an organization through its default active `:mail` connection, and
  through the platform mailer when there is none or it fails. Sign-in and
  account mail always use the platform mailer.

## Non-Goals

- Preset settings for named mail services; a product ships them as data.
- Receiving mail, bounces (`read-bounces-back-into-the-outbox`), DKIM
  signing.
- Retries and receipts of customer mail; with
  `deliver-outbound-messages-with-receipts` a product queues mail through
  `enqueue/4` on this provider.
- The platform's own relay (`send-mail-through-a-host-mail-relay`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-306` to `platform/FR-310`.

## Impact

- `lagrange_kernel`: `Lagrange.Integrations.Providers.Smtp`;
  `Lagrange.Mailer.Smtp` (the gen_smtp answer mapping and redaction,
  shared with `Lagrange.Mailer.Relay`); `Context.record/4` for a
  non-HTTP exchange; `Lagrange.Integrations.Channels.Mail`;
  `Lagrange.Accounts.Notification.Channel` passing the recipient's tenant
  to the email adapter; `gen_smtp` as a dependency when
  `send-mail-through-a-host-mail-relay` has not added it; usage rules.

## Consumers

- RESHER: `lib/resher/integrations/directions/email.ex` today, and the
  SMTP provider of change 08 (design "SMTP") with presets as product data.
- Reelsberry: a studio's call sheets and invoices sent from the studio's
  own address.

Cost: one provider, one channel adapter, one shared mapping module, about
600 lines with tests.
Escape hatch: a product that declares no `:smtp` provider and no
`Channels.Mail` adapter sends every mail through `Lagrange.Mailer` as
before.
