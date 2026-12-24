## 1. The message and its queueing

- [ ] 1.1 Write `platform/FR-296/S1` and `S2` first in `packages/lagrange_kernel/test/lagrange/integrations/enqueue_test.exs` with a stub provider; then add `Lagrange.Integrations.Message` (tenant by attribute, the state machine, identity `unique_key`, `ProductAllows` reads, the migration) and `Lagrange.Integrations.enqueue/4` upserting the message and recording the `:deliver_message` outbox effect in the caller's transaction (D1, D2). Verify both scenarios. Oracle: an `enqueue` that inserts without `upsert_identity` raises on the second click and fails S1; an `enqueue` that calls the provider before commit makes one call in S2 and fails it. {tokens: 50000}
- [ ] 1.2 Write `platform/FR-296/S3` first in `test/lagrange/integrations/enqueue_property_test.exs` as a StreamData property over queueings, rollbacks and repeated jobs; then fix what it finds. Verify S3 over 200 runs. Oracle: a worker that is not unique per message and step runs two jobs for one message and the stub counts two accepted calls for a key. {tokens: 30000} {tier: standard}

## 2. Attempts, backoff and lost replies

- [ ] 2.1 Write `platform/FR-297/S1` to `S3` first in `test/lagrange/integrations/delivery_retry_test.exs`; then add `Lagrange.Integrations.Backoff.delay/2` with an injectable random source, `Delivery.attempt/1` (claim, call outside the transaction, record), worker `Lagrange.Integrations.Workers.Deliver` on queue `:integrations`, and `requeue/2` and `cancel/2` (D3, D4). Verify the three scenarios and a Backoff unit property (never below `retry_after`, growing without jitter). Oracle: a backoff that ignores `retry_after` schedules a 30 s retry for a 120 s `retry_after` and fails the property; a `requeue` that keeps `attempts` leaves S3 at 9. {tokens: 55000} {tier: standard}
- [ ] 2.2 Write `platform/FR-298/S1` to `S3` first in `test/lagrange/integrations/lost_reply_test.exs`, ending the first job between the provider call and the record; then add the lease check, `Context.reference`, struct `Lagrange.Integrations.Sent`, the amended optional `lookup/2` and the optional `Direction.delivery/0` (D5, D6). Verify the three scenarios. Oracle: an attempt that skips the lookup when `sending_since` is past the lease sends twice in S1; a `delivery/0` default of `:outcome_required` fails S2. {tokens: 45000} {tier: standard}

## 3. Receipts, the end and paused connections

- [ ] 3.1 Write `platform/FR-299/S1` and `S2` first in `test/lagrange/integrations/poll_test.exs`; then add the optional `Direction.poll_schedule/0`, the poll step in `Delivery`, `record_poll` and the kernel `:sms` schedule (D5). Verify both scenarios. Oracle: a poll that schedules the next step from the first acceptance instead of the step index polls forever in S2. {tokens: 30000} {tier: standard}
- [ ] 3.2 Write `platform/FR-300/S1` first in `test/lagrange/integrations/final_handler_test.exs` with a fixture order and a handler that raises once; then add behaviour `Lagrange.Integrations.Handler` and the `:message_final` outbox effect on the final transitions (D7). Verify S1. Oracle: calling the handler inside the `reject` transaction rolls the rejection back when the handler raises, and S1's message stays `sending`. {tokens: 25000} {tier: standard}
- [ ] 3.3 Write `platform/FR-301/S1` and `S2` first in `test/lagrange/integrations/drain_test.exs`; then make `Delivery` leave a draft or paused connection's message queued without counting, add the `waiting` read and the drain change on the sibling's `activate` and `resume` (D3, D8). Verify both scenarios. Oracle: counting the attempt before reading the connection state leaves S1's messages at attempt 1; a drain that enqueues all jobs at once without chaining sends out of order under two workers and fails S2. {tokens: 35000} {tier: standard}

## 4. Products and the SMS channel

- [ ] 4.1 Write `platform/FR-302/S1` first in `test/lagrange/integrations/outbound_product_test.exs` with a fixture product declaring direction `:pager`; then add `max_attempts/0` with its default and switch `Lagrange.Integrations.Channels.Sms` to `enqueue/4` with key `notification:<id>:sms` (D5, D9). Verify S1 and the sibling's `sms_channel_test.exs`. Oracle: reading `max_attempts` from config instead of the direction fails the `:pager` message after 8 attempts in a variant of S1 with four failures. {tokens: 25000} {tier: standard}
- [ ] 4.2 Emit `[:lagrange, :integrations, :message, :attempt]` and `[:lagrange, :integrations, :message, :final]`; assert them in `delivery_retry_test.exs`. Verify the assertions. Oracle: emitting `:final` from the action instead of after commit emits it for a rolled-back transition, which the test catches. {tokens: 10000}

## 5. Docs

- [ ] 5.1 Extend `packages/lagrange_kernel/usage-rules/integrations.md`: `enqueue/4` and keys, direction guarantees, `lookup/2` and the client reference, the handler, what the product writes versus gets; add the `CHANGELOG.md` entry. Verify `mix precommit`'s `package_surface` step passes. {no-behavior: documentation} {tokens: 10000} {tier: standard}

## 6. Gates

- [ ] 6.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate deliver-outbound-messages-with-receipts --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000} {tier: standard}
