## Why

`connect-an-organization-to-outside-providers` gives a product one call,
`Lagrange.Integrations.deliver/4`, that sends a message once and answers.
A product that sends a customer an SMS or an invoice by mail needs more:
the send must be queued with the change that caused it and never sent twice
for one click, a network error must be retried with growing pauses, a reply
lost after the provider accepted must not become a second SMS, and the
provider's later "delivered" or "rejected" must reach the message. RESHER's
change 08 wrote all of this (`ExternalMessage`, `Workers.Deliver`,
`Backoff`, `PollStatus`, `Drain`); by the owner's rule (RESHER change 08,
SCR-003) it belongs to the platform, and the next product that sends SMS
would write it again. The outbox it builds on runs an effect once per key
(`packages/lagrange_kernel/lib/lagrange/outbox.ex:33`) but holds no message
state, receipt or lookup.

## What Changes

- **An outbound message, queued once per key.** `Lagrange.Integrations.enqueue/4`
  writes a `Lagrange.Integrations.Message` for a direction and an
  idempotency key in the caller's transaction and records its delivery with
  `Lagrange.Outbox.record/1`. A second enqueue with the key returns the first
  message; a rolled-back caller leaves neither message nor call.
- **Delivery with retries.** Each attempt is counted on the message. A
  transient failure is retried after a growing, jittered pause, or after the
  provider's `retry_after`; a permanent one fails the message at once; a
  member's `requeue` starts the count again.
- **A lost reply is looked up, not resent.** An attempt whose reply never
  arrived asks the provider's `lookup/2` before sending again. Without
  `lookup/2`, a direction declared at-least-once resends and marks the
  message resent; a direction declared outcome-required fails it as "outcome
  unknown".
- **Receipts and polling.** An accepted message keeps the provider's
  receipt; a direction with a poll schedule asks `lookup/2` at growing
  intervals until delivered, rejected or the schedule ends.
- **A final state tells the product once.** An optional handler module named
  at enqueue gets the message when it is delivered, rejected, failed or
  cancelled, after the state commits.
- **A paused connection holds its messages.** No attempt is spent while a
  connection is paused or a draft; resuming it sends what waited in enqueue
  order.
- **The kernel SMS channel queues** its notification messages through
  `enqueue/4`, so they get retries and receipts.

## Non-Goals

- Rate limits per connection; that is `pace-calls-per-connection`.
- An SMTP provider; that is `send-organization-mail-through-its-own-smtp-connection`.
- Screens: the outbox list, the "Retry" button and the per-connection
  counts are the product's, over the reads this change adds.
- Inbound messages and two-way sessions.
- Moving webhook deliveries onto messages.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-296` to `platform/FR-302`.

## Impact

- `lagrange_kernel`: resource `Lagrange.Integrations.Message` and its
  migration; `Lagrange.Integrations.enqueue/4`, `requeue/2`, `cancel/2`;
  `Lagrange.Integrations.Delivery` (one attempt), `Backoff`, worker
  `Lagrange.Integrations.Workers.Deliver`; optional callbacks on
  `Lagrange.Integrations.Direction` (`delivery/0`, `max_attempts/0`,
  `poll_schedule/0`); behaviour `Lagrange.Integrations.Handler`;
  `Context.reference`; the `lookup/2` argument; a drain on
  `Connection.activate` and `resume`; `Channels.Sms` switched to
  `enqueue/4`; usage rules.
- Calls to `deliver/4` are unchanged.
- Builds on `put-the-outbox-on-oban` (`platform/FR-152`): the outbox
  effect runs on its own job, and message attempts stay on the message.
- The `lookup/2` argument and `Context.reference` are amended in
  `connect-an-organization-to-outside-providers` by its SCR-001
  (`scr/001-lookup-has-no-external-id-after-a-lost-reply.md`).

## Consumers

- RESHER: `lib/resher/integrations/backoff.ex` and
  `lib/resher/integrations/receipt.ex` today, and the message resource,
  delivery worker and status poll of change 08 (design D3 and D5), are what
  this replaces; 08 keeps only its idempotency keys and its handler.
- Reelsberry: shift reminders by SMS, which must not reach a performer
  twice after a gateway timeout.

Cost: one resource with a state machine, one worker, one pure backoff
module, three optional direction callbacks and one handler behaviour,
about 1,000 lines with tests.
Escape hatch: a product calls `Lagrange.Integrations.deliver/4` directly
and gets one synchronous attempt with no row, as before.
