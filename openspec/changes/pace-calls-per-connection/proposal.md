## Why

A provider limits how often one account may call it: an SMS gateway
answers 429 after 60 messages a minute, a mail server closes the session
after a burst. With `deliver-outbound-messages-with-receipts`, a resumed
connection drains its backlog in one burst, and a 429 counts as a failure (`Lagrange.Http` maps it to `:refused`,
`packages/lagrange_kernel/lib/lagrange/http.ex:64-65`):
eight of them fail the message and five pause the connection, though
nothing is wrong but the pace. RESHER change 08 (SCR-003) asks the platform
for a per-connection limit and a `throttled_until` that defers without
spending attempts; the next product with a gateway needs the same.

## What Changes

- **A rate per connection.** `Lagrange.Integrations.Connection` gains
  `rate_per_minute`; a provider declares its default through the optional
  `rate_limit/0` callback, an owner may lower or raise it with `set_rate`.
  Before each attempt, `Lagrange.Integrations.Pace.take/1` reserves the
  connection's next slot in one atomic update; when the slot is later, the
  attempt is rescheduled to it and no attempt is counted.
- **A provider's "slow down" is honoured.** A `Failure` with `throttled?:
  true` sets the connection's `throttled_until` to now plus `retry_after`,
  or a default pause; every message of the connection waits until then,
  and the answer counts neither as an attempt nor as a connection failure.
- Telemetry `[:lagrange, :integrations, :paced]`.

## Non-Goals

- Limits per organization across connections, or per day (`accounts/FR-036`
  keeps the platform mailer's daily limit).
- Limits on inbound calls; `lagrange_web_kit`'s Hammer limits stay as they
  are.
- Preset rates for named providers; those are the product adapter's
  `rate_limit/0`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-303` to `platform/FR-305`.

## Impact

- `lagrange_kernel`: attributes `rate_per_minute`, `throttled_until` and
  `pace_at` on `Lagrange.Integrations.Connection` with a migration; actions
  `set_rate` and `throttle`; `Lagrange.Integrations.Pace`; the optional
  `Provider.rate_limit/0`; the additive `Failure.throttled?` field;
  `Lagrange.Http` mapping 429 to a throttled failure with its
  `Retry-After`; `Lagrange.Integrations.Delivery` taking a slot before each
  attempt; usage rules.

## Consumers

- RESHER: `lib/resher/integrations/provider.ex` declares the SMS
  provider whose gateway limits calls per account (change 08, SCR-003).
- Reelsberry: shift reminders sent to a whole cast at once through one
  studio gateway.

Cost: three attributes, two actions, one module with one SQL update,
about 350 lines with tests.
Escape hatch: a connection with `rate_per_minute` nil and a provider
without `rate_limit/0` is never paced.
