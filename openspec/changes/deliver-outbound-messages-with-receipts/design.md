## Context

`connect-an-organization-to-outside-providers` (approved, being built on
`lane/platform-gaps`) gives the kernel `Lagrange.Integrations.Connection`,
the `Provider` and `Direction` behaviours, `Context`, `Receipt`, `Failure`
and `Lagrange.Integrations.deliver/4`: one synchronous attempt with no row.
Its design names this change as the next step: a message record, backoff
from `Failure.retry_after`, `lookup/2` polling and a drain on resume.

`record-each-outside-exchange-redacted` logs every outside call masked,
keyed by `message_ref`. `Lagrange.Outbox.record/1` already queues an
effect in the caller's transaction and runs it after commit, once per key.
`put-the-outbox-on-oban` (approved) moves attempt state onto the Oban job.

RESHER change 08 (design D3, D5, SCR-003) wrote `ExternalMessage`,
`Workers.Deliver`, `Backoff`, `PollStatus` and `Drain`; by the owner's rule
the generic part moves here, and RESHER keeps only its keys and handler.

## Goals / Non-Goals

**Goals:**

- One call queues an outbound message with the change that caused it, once
  per key.
- Retries with growing pauses, honouring `retry_after`; no attempt spent
  while a connection is paused.
- A lost reply never becomes a second SMS where the provider can answer.
- Receipts and polling to a final state, and one call to the product's
  handler at the end.
- Products declare guarantees per direction; they write no delivery code.

**Non-Goals:**

- Rate limits (`pace-calls-per-connection`), SMTP
  (`send-organization-mail-through-its-own-smtp-connection`), screens,
  inbound messages, webhooks.

## Decisions

**D1. `Lagrange.Integrations.Message`, tenant by attribute, with a state
machine.** States `queued`, `sending`, `accepted`, `delivered`, `rejected`,
`failed`, `cancelled` through `ash_state_machine`. Attributes per the
contract: direction, connection, key, a stable `reference`, payload,
attempts and `max_attempts`, `next_attempt_at`, `sending_since`, `resent?`,
`external_id`, `receipt`, `last_error`, `polled_at`, `poll_step`, the
source record (`source_type`, `source_id`) and the handler module name.
Identity `unique_key` on `[:direction, :key]` within the tenant.
Alternative: one row per attempt. Rejected: the product reads one state per
message; attempts are already in the exchange log. Enforcement: the
identity and the state machine's transitions; `FR-296/S1` and `FR-297`.

**D2. Queue through the outbox, attempt in a job.** `enqueue(tenant_id,
direction, message, opts)` (opts `:key` required, `:connection_id`,
`:source`, `:handler`) upserts the message with `upsert_identity:
:unique_key`, returning the existing row, and calls
`Lagrange.Outbox.record/1` with effect `:deliver_message` and key
`message:<id>:<attempt generation>` in the same transaction. The outbox run
enqueues `Lagrange.Integrations.Workers.Deliver` (queue `:integrations`,
unique per message id and step); the worker calls
`Lagrange.Integrations.Delivery.attempt/1`. Retries and polls are further
`Deliver` jobs scheduled at `next_attempt_at`. Attempts are counted on the
message, not on Oban: a job that snoozes or is rescheduled for pacing or a
paused connection spends nothing (the `accounts/FR-036` rule).
The outbox effect itself runs on its own Oban job under
`put-the-outbox-on-oban` (`platform/FR-152`: an effect's attempts live on
its job); that job only hands the message to `Deliver`, and the message's
delivery attempts live on the message row, which the product reads.
Alternative: insert the Oban job directly in the caller's transaction, no
outbox hop. Rejected (orchestrator, 2026-11-19): it gives a second "after
commit" path beside the outbox that every other effect uses. Enforcement: `FR-296/S2` (rollback sends nothing) and the
`FR-296/S3` property.

**D3. One attempt: claim, call outside the transaction, record.**
`Delivery.attempt/1` (1) loads the message and its connection; a draft or
paused connection leaves the message `queued`, no attempt counted, no job
scheduled; (2) moves `queued` to `sending` with `attempts + 1` and
`sending_since = now()` in one atomic update and commits; (3) calls
`deliver/2` on the provider through `Lagrange.Integrations.deliver/4`'s
internals with `Context.reference` set, never inside a transaction; (4)
records `accept` with the `Receipt`, `deliver` or `reject` for a final
receipt, `retry_later` with `next_attempt_at = now + Backoff.delay(...)`,
or `fail`. Finding a message in `sending` with `sending_since` older than
the lease (`2 * Lagrange.Http` timeout, 60 s by default) means the last
reply was lost: see D6. Alternative: hold a row lock across the call.
Rejected: a lock across a 30 s outside call blocks the pool. Enforcement:
`FR-298/S1`.

**D4. `Lagrange.Integrations.Backoff.delay(attempt, retry_after)`, pure.**
`max(retry_after, min(30 s * 2^(attempt - 1), 6 h))`, with +/-20% jitter
from an injectable random source. Alternative: Oban's default backoff.
Rejected: it ignores `retry_after` and counts Oban attempts, not ours.
Enforcement: `FR-297/S1` and a unit property (monotone without jitter,
never below `retry_after`).

**D5. Guarantees declared per direction.** Optional callbacks on
`Lagrange.Integrations.Direction`, each with a platform default:
`delivery/0` (`:at_least_once` or `:outcome_required`, default
`:at_least_once`), `max_attempts/0` (default 8), `poll_schedule/0` (a list
of seconds after acceptance, default `[]`). Kernel `:sms`:
`:at_least_once`, 8
attempts, and polls at 60, 300, 900, 3600 and then every 21,600 s up to
72 h. Kernel `:mail`: no poll. Alternative: options on each `enqueue`
call. Rejected: the guarantee belongs to the kind of message, and every
call site would repeat it. Enforcement: `FR-302/S1` and `FR-298/S2`, `S3`.

**D6. `lookup/2` takes what was sent, not only an external id.** The
sibling declares `lookup(ctx, external_id)` and calls it nowhere. After a
lost reply there is no external id, so this change amends the optional
callback to `lookup(ctx, %Lagrange.Integrations.Sent{reference,
external_id, accepted_at})` returning `{:ok, Receipt.t()} | :unknown |
{:error, Failure.t()}`. `Context` gains `reference`: a stable client id
per message (a hash of tenant, direction and key), which a provider sends
as its client message id so it can answer a lookup by it. A provider
without `lookup/2` answers nothing: D5's `delivery/0` decides (resend and
mark `resent?`, or fail as "outcome unknown"). Polling (`FR-299`) calls the
same callback with the external id. Alternative: keep `lookup(ctx,
external_id)` and add `lookup_by_reference/2`. Rejected: two callbacks for
one question. The sibling is approved, so the amendment is its
SCR `connect-an-organization-to-outside-providers/scr/001-lookup-has-no-external-id-after-a-lost-reply.md`,
which the orchestrator decided on 2026-11-19 to accept as recommended. Enforcement: `FR-298/S1` to `S3`.

**D7. The end reaches the product once.** Behaviour
`Lagrange.Integrations.Handler` with `on_final(Message.t()) :: :ok |
{:error, term()}`. The final transitions (`deliver`, `reject`, `fail`,
`cancel`) record an outbox effect `:message_final` keyed by message id, so
the handler runs after commit, once, retried on failure, and never changes
the message. The source record is only named, never written.
Alternative: telemetry only. Rejected: telemetry is not durable.
Enforcement: `FR-300/S1`.

**D8. Paused connections drain on resume.** The sibling's `activate` and
`resume` actions gain an after-transaction change that enqueues one
`Deliver` job per message read by `waiting` (connection, state `queued`,
ordered by `inserted_at`), chained so the next starts after the previous
attempt. Enforcement: `FR-301/S2`.

**D9. The SMS channel queues.** `Channels.Sms.deliver/3` calls `enqueue/4`
with key `notification:<id>:sms` instead of `deliver/4`. Enforcement: the
sibling's `sms_channel_test.exs` keeps passing with the new path.

### Reuse record

| Need | Reused | Why not new |
|---|---|---|
| After-commit, once per key | `Lagrange.Outbox.record/1` | the platform's one after-commit path |
| Jobs and scheduling | Oban, queue `:integrations` | already the job runner |
| States | `ash_state_machine` | project rule |
| Logging each call | `Lagrange.Http` `log:` from the sibling | one exchange log |
| Defer without counting | `accounts/FR-036` pattern | same rule, applied per message |
| Provider calls | `Provider`, `Context`, `Receipt`, `Failure` | the sibling's interface |

## Risks / Trade-offs

- A provider that ignores the client reference cannot answer a lookup;
  at-least-once directions may then send twice after a lost reply. The
  message is marked resent, and the guarantee is declared, not hidden.
- Message rows grow with traffic; retention is the product's (a later
  change can add a declared retention like the exchange log's).
- The drain sends a backlog in a burst; `pace-calls-per-connection` bounds
  it.

## Migration Plan

One migration adds the messages table. No data moves. The SMS channel
switches to `enqueue/4`; notifications already sent keep their outbox runs.
RESHER change 08 replaces its own message resource with this one before it
ships, so nothing is migrated there.

## Open Questions

None. D2 (the outbox hop) and D6 (the `lookup/2` SCR) were decided by the
orchestrator on 2026-11-19.

## Forward review

### Related changes

`mix gatehouse.openspec.related "outbound message retry backoff receipt
lookup poll"`: `accounts/FR-036` (defer without counting attempts),
`accounts/FR-009` (three answers of a provider), `webhooks/FR-003` and
`FR-004` (endpoint retries, unchanged), `platform/FR-121` and `FR-122`
(the outbox). Depends on `connect-an-organization-to-outside-providers`
(and its SCR-001) and `put-the-outbox-on-oban` (`platform/FR-152`, the
effect job D2 builds on); uses the exchange log of
`record-each-outside-exchange-redacted` through the first. `read-bounces-back-into-the-outbox`
reads mail bounces; a later step can feed them into `reject`.

### Options

One-way door: the messages table, `enqueue/4`, the `Handler` behaviour and
the `lookup/2` argument are stored data and a public interface.

Criteria, in order: never two SMS for one click; no attempt spent while
deferred; one call for the product; nothing per product but keys and a
handler.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| A. Kernel message row, outbox to Oban, attempts on the row (chosen) | medium | one row and a few jobs per message | rows grow | ~1,000 |
| B. Attempts on Oban jobs only, no row | low | no product reads, no receipts | lost state on job prune | ~500 |
| C. Each product keeps its own message resource (RESHER 08 as is) | none here | N copies of retry and lookup | drift, double sends | ~800 per product |
| Choice | A | | | |

Switch if: Oban Pro workflows become a platform dependency; then the drain
order and attempt chain can move onto them without changing `enqueue/4`.

### Load and time budget

Per message: one upsert and one outbox row in the caller's transaction
(two inserts, under 2 ms), then per attempt two updates and one outside
call off the request path. A poll is one job and one lookup call.

### Complexity

O(1) per attempt; the drain is O(waiting messages of one connection),
read in pages of 500.

### Resource bounds

No new process. Jobs per message bounded by `max_attempts` plus the poll
schedule's length (13 for kernel `:sms`). The `integrations` queue limit is
config (`config :lagrange_kernel, Oban, queues: [integrations: 10]`).

### Recursion and re-entry

A final handler that queues another message gets a new key; the same key
returns the same message, so a handler cannot loop on itself. The pause
notification of the sibling goes through `Notify`, whose SMS channel
refuses a paused connection, so a failing SMS connection does not queue
into itself.

### Failure and degraded mode

A provider outage retries with backoff up to the limit, then fails the
message and calls the handler; the sibling pauses the connection after its
failure limit, and messages wait instead of spending attempts. A crash
mid-attempt is found by the lease and resolved by D6.

### Security and tenancy

Tenant by attribute; reads `for_source`, `for_connection` and `waiting`
under `ProductAllows`; `requeue` and `cancel` through the product's
authority. Payloads are logged only through the masked exchange log.

### Public interface

```elixir
{:ok, message} =
  Lagrange.Integrations.enqueue(tenant_id, :sms, %{to: phone, text: text},
    key: "order-17:ready:sms",
    source: {MyApp.Orders.Order, order.id},
    handler: MyApp.Orders.SmsOutcome)

defmodule MyApp.Orders.SmsOutcome do
  @behaviour Lagrange.Integrations.Handler
  def on_final(%Lagrange.Integrations.Message{state: state}), do: ...
end

defmodule Reelsberry.Integrations.Pager do
  @behaviour Lagrange.Integrations.Direction
  def validate(message), do: ...
  def delivery, do: :outcome_required
  def max_attempts, do: 3
  def poll_schedule, do: []
end
```

Telemetry: `[:lagrange, :integrations, :message, :attempt]` (measurements
`duration`; metadata tenant, direction, connection, attempt, outcome) and
`[:lagrange, :integrations, :message, :final]` (state, attempts).

### Second and third step

Second: rate limits per connection (`pace-calls-per-connection`) defer
attempts without spending them, through the same reschedule. Third: a
provider callback receives status pushes (webhooks in) and feeds
`deliver`/`reject` without polling.

### Grounding

`packages/lagrange_kernel/lib/lagrange/outbox.ex` (`record/1`, upsert by
key), `packages/lagrange_kernel/lib/lagrange/accounts/identity_mail.ex`
(`{:snooze, seconds}` for a daily limit), the sibling's design D4 and D5,
RESHER change 08 design D3 and D5.
