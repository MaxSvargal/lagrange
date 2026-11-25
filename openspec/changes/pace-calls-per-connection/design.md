## Context

`deliver-outbound-messages-with-receipts` (draft) attempts each message in
a `Workers.Deliver` job, counts attempts on the message and leaves a
message waiting, uncounted, while its connection is paused. Nothing yet
spaces the calls of one connection: a drain on resume sends the whole
backlog at once, and a provider's 429 reaches `Lagrange.Http` as `kind:
:refused` (`packages/lagrange_kernel/lib/lagrange/http.ex`), so it becomes
an attempt and a connection failure. RESHER change 08 (SCR-003) needs a
per-connection rate and a `throttled_until` that spends no attempts.

The only rate limiter in the platform is Hammer 7.5 in `lagrange_web_kit`,
an ETS bucket per node for inbound requests.

## Goals / Non-Goals

**Goals:**

- No more than a connection's rate of calls start in any minute, across
  nodes.
- Waiting for the rate or for a provider's pause spends no attempt and no
  connection failure.
- A provider declares its default rate once; an owner can change it.

**Non-Goals:**

- Daily quotas, per-organization limits across connections, inbound
  limits.

## Decisions

**D1. Pace in Postgres, one atomic update per slot.** Each connection
holds `pace_at`, the earliest start of its next call (GCRA, a virtual
schedule). `Lagrange.Integrations.Pace.take(connection)` runs one
statement:

```sql
UPDATE integration_connections
SET pace_at = greatest(pace_at, now(), coalesce(throttled_until, now()))
              + make_interval(secs => 60.0 / :rate)
WHERE id = :id
RETURNING pace_at - make_interval(secs => 60.0 / :rate) AS slot
```

and answers `:ok` when the slot is now or `{:wait, ms}` when it is later.
The row lock serializes concurrent takers on every node; no new process or
dependency. A connection without a rate skips the update unless
`throttled_until` is in the future. Alternative B: Hammer in ETS with a
per-node share of the rate. Rejected: per-node shares drift when nodes
join or leave, and a backlog drained on one node still bursts. Alternative
C: Oban Pro's rate-limited queues. Rejected: a paid dependency and a queue
per connection. Enforcement: `FR-303/S1` and `S2`.

**D2. A wait reschedules the job, not the attempt.** `Delivery.attempt/1`
takes a slot after reading the connection state and before claiming the
message (deliver D3). On `{:wait, ms}` the worker returns `{:snooze,
ceil(ms / 1000)}`: the message stays `queued`, its `attempts` unchanged,
the `accounts/FR-036` rule. Polls take a slot too. Activation's `check`
does not: an owner waiting a minute for "Check" is worse than one extra
call. Enforcement: `FR-303/S1` (attempt count 1).

**D3. The rate: owner's, else provider's, else none.** Attribute
`rate_per_minute` (nullable, 1 to 60,000) set by `set_rate` through the
product's authority; optional provider callback `rate_limit/0 ::
pos_integer() | nil`, read when the attribute is nil. Alternative: a rate
per direction. Rejected: the limit belongs to the provider account, and
two connections of one direction may have different plans. Enforcement:
`FR-303/S3`, `FR-305/S1`.

**D4. "Slow down" is a third kind of failure.** `Lagrange.Integrations.Failure`
gains the additive field `throttled?` (default false). `Lagrange.Http`
maps 429 to `kind: :throttled` with `retry_after` parsed from
`Retry-After` (seconds or an HTTP date), instead of `:refused`; providers
using `Context.request/3` get a `Failure{throttled?: true, retry_after:}`
from the sibling's mapping. On such a failure `Delivery` runs the internal
`throttle` action: `throttled_until = max(throttled_until, now +
(retry_after || default))` where the default is
`config :lagrange_kernel, Lagrange.Integrations, throttle_pause: 60`. It
resets the message to `queued` without counting the attempt and does not
call `record_failure`. Alternative: treat 429 as a transient failure with
`retry_after`. Rejected: it spends attempts and, after five, pauses a
healthy connection. Enforcement: `FR-304/S1`, `S2`, `FR-305/S1`.

**D5. Telemetry.** `[:lagrange, :integrations, :paced]` with
measurements `wait_ms` and metadata tenant, connection, provider and
reason (`:rate` or `:throttled`).

### Reuse record

| Need | Reused | Why not new |
|---|---|---|
| Atomic, cluster-wide counter | the connection row and Postgres | no new store, survives restarts |
| Defer without counting | Oban `{:snooze, s}`, the `accounts/FR-036` rule | the platform's way to wait |
| Provider answer kinds | `Failure` and `Lagrange.Http` from the sibling | one answer model |

## Risks / Trade-offs

- One row update per call adds a write on a hot row; at 60,000 per minute
  that is 1,000 updates a second on one row, which is the ceiling the
  constraint sets. Typical gateways allow 1 to 100 per second.
- Mapping 429 to `:throttled` changes what existing `Lagrange.Http`
  callers see for 429; the webhook and identity-mail callers treat every
  non-success kind the same today, which the test of each keeps.

## Migration Plan

One migration adds three nullable columns. Existing connections have no
rate until their provider declares one; nothing is backfilled.

## Open Questions

None. The orchestrator decided D4 on 2026-11-19: this change adds the
`Failure.throttled?` field and the 429 mapping in `Lagrange.Http`; no
approved change specifies either, so no SCR is needed.

## Forward review

### Related changes

`mix gatehouse.openspec.related "rate limit throttle 429 connection
pace"`: `accounts/FR-036` (a provider's daily limit defers mail without
counting), `webhooks/FR-003` (endpoint retries), the Hammer limits of
`lagrange_web_kit` (inbound, unchanged). Depends on
`deliver-outbound-messages-with-receipts`; amends the `Failure` struct of
`connect-an-organization-to-outside-providers`.

### Options

One-way door: `rate_per_minute` and `rate_limit/0` are a public interface;
the GCRA column is internal and can be replaced.

Criteria, in order: never above the provider's limit across nodes; no
attempt spent waiting; no new dependency.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| A. GCRA on the connection row in Postgres (chosen) | low | one row update per call | hot row at very high rates | ~350 |
| B. Hammer ETS, rate split per node | low | drift with node count | bursts above the limit | ~300 |
| C. Oban Pro rate-limited queue per connection | medium | a queue per connection | paid, global queue churn | ~250 |
| Choice | A | | | |

Switch if: a connection needs more than 1,000 calls a second; then move the
schedule to a sharded counter behind `Pace.take/1`.

### Load and time budget

One indexed single-row update per call, under 1 ms.

### Complexity

O(1) per call.

### Resource bounds

No process, no table; three columns. Snoozed jobs are bounded by waiting
messages.

### Recursion and re-entry

None: `take/1` is one statement; a snoozed job re-enters `attempt/1` from
the top.

### Failure and degraded mode

If the update fails, the attempt fails as a transient error and retries
with backoff; the provider is not called unpaced.

### Security and tenancy

`set_rate` through the product's authority; `throttle` internal only;
values bounded by constraint.

### Public interface

```elixir
defmodule MyApp.Integrations.Gateway do
  @behaviour Lagrange.Integrations.Provider
  def rate_limit, do: 60
  def deliver(ctx, message) do
    case Lagrange.Integrations.Context.request(ctx, :send, req) do
      {:error, %Lagrange.Integrations.Failure{throttled?: true}} = throttled -> throttled
      other -> other
    end
  end
end

Lagrange.Integrations.Connection.set_rate(connection, 30, actor: owner)
```

### Second and third step

Second: a daily quota per connection (`quota_per_day`) on the same row,
replacing the mailer's own daily counter. Third: show the next free slot
on the product's connection screen.

### Grounding

`packages/lagrange_kernel/lib/lagrange/http.ex` (`answer/3` maps 429 to
`:refused`), `packages/lagrange_kernel/lib/lagrange/accounts/identity_mail.ex`
(`{:snooze, seconds}`), the deliver draft's D3, RESHER change 08 SCR-003.
