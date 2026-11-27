## Why

An organization that sends SMS through its own provider account, mail
through its own SMTP server, or orders through a marketplace API needs to
store the account, test it, choose a default, and stop using it when it
keeps failing. The platform has one per-tenant provider choice, for
payments (`billing/FR-030`), built for payments only, and one failure run,
for webhook endpoints (`packages/lagrange_kernel/lib/lagrange/webhooks/endpoint.ex:97-101`,
`:161-183`). Everything else a product writes itself; RESHER's change 08
wrote a connection resource, a provider registry, a check-before-activate
rule and a pause-after-failures rule. The next product that talks to an
SMS gateway would write them again.

## What Changes

- **Providers by declaration.** A product declares the providers it offers
  in its product declaration: `integrations do provider :smsc, direction:
  :sms, adapter: MyApp.Smsc end`. A provider marked a stub is offered in
  development and test only.
- **Directions by declaration.** `direction :sms, adapter:
  Lagrange.Integrations.Directions.Sms` names what kind of message a
  provider carries; the kernel ships `:sms` and `:mail`, a product may add
  its own.
- **A provider behaviour.** `check/1` and `deliver/2`, with an optional
  `lookup/2` over the sent message, over a context that carries the
  connection's settings, its revealed credentials, a stable reference for
  the message, and a `request/3` that logs and redacts each call.
- **Connections per organization.** A kernel resource with a state machine
  (draft, active, paused, archived): activation and resumption run `check`
  first; one default per direction; credentials stored as declared secrets.
- **A failure run pauses it.** After a configured number of failed
  deliveries in a row the connection pauses, and members subscribed to the
  platform subject `integration_failing` are told.
- **Notifications reach provider channels.** A kernel SMS channel adapter
  delivers through the organization's default SMS connection and answers
  `available_for?/1`, so an organization without one falls back to email.
- **SMS segments.** `Directions.Sms.segments/1` counts parts by GSM 03.38
  or UCS-2.

## Non-Goals

- Retries, backoff, delivery receipts and polling; that is the later
  `deliver-outbound-messages-with-receipts`.
- Rate limits per connection; that is the later `pace-calls-per-connection`.
- An SMTP provider; that is the later
  `send-organization-mail-through-its-own-smtp-connection`.
- Moving webhook endpoints onto connections.
- Screens.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-289` to `platform/FR-295`.

## Impact

- `lagrange_kernel`: the `integrations` section in `Lagrange.Product.Dsl`
  and `Lagrange.Product.Declaration`; `Lagrange.Integrations.Connection`
  (resource, migration); `Lagrange.Integrations.Provider`,
  `Lagrange.Integrations.Direction`, `Context`, `Receipt`, `Failure`;
  `Lagrange.Integrations.Directions.Sms` and `.Mail`;
  `Lagrange.Integrations.Channels.Sms`; platform subject
  `integration_failing` and its sender; `Lagrange.Integrations.deliver/4`;
  usage rules.
- Depends on `encrypt-connection-credentials-at-rest`,
  `record-each-outside-exchange-redacted`,
  `keep-in-app-notifications-in-an-inbox` (`Notify`) and
  `declare-default-channels-per-subject` (`available_for?/1`).

## Consumers

- RESHER: `lib/resher/integrations/provider.ex`,
  `lib/resher/integrations/registry.ex`, `lib/resher/integrations/ctx.ex`
  and `lib/resher/integrations/failure.ex` run this today.
- Reelsberry: shift reminders by SMS through each studio's own gateway.

Cost: one resource with a state machine, four behaviours and structs, one
DSL section, one channel adapter, about 900 lines with tests.
Escape hatch: a product that declares no `integrations` section gets no
table rows, no channel and no subject.
