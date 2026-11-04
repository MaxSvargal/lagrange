## Context

See proposal.md, Why. Facts that shape the design:

- `Lagrange.Outbox` records an effect with its job in the caller's
  transaction, runs it at most once to success per name and key, retries
  and records attempts (`platform/FR-021`).
- `Ash.Signals.Delivery.deliver/4` is called during the signal's phase
  with a `Context` carrying the actor, tenant and signal path; a later
  delivery stores signals with `Ash.Signals.dump/3`, loads them with
  `load/3` and finds the listener with `Ash.Resource.Info.signal_listener/2`.
- Ash's guides point at-most-once messages after commit to notifiers, not
  signals. A reaction that must happen needs a durable delivery.
- `AshOban.Signals` (ash_oban 0.10) implements `Ash.Signals.Delivery`: it
  inserts an Oban job in the emitting transaction, unique by `signal_id`
  (a UUIDv7) by default, with queue, priority, attempts and tags per
  listener. A job that ran its listener and stopped before completing runs
  again. Lagrange pins 0.8.14.
- The outbox identity is `[:effect, :key]` (`outbox/run.ex:203`) while the
  entry carries a tenant.
- Listeners run with the emitter's actor and tenant. A stored actor must be
  a reference, for the reason `act-for-a-person-through-ash-actions` D1
  gives.

## Goals / Non-Goals

Goals: every reaction has one obvious place, and a lost reaction is
impossible by construction. Non-goals beyond the proposal: no ordering
guarantee across listeners; a listener that needs order reads its state.

## Decisions

### D1. Adopt `AshOban.Signals`, add a receipt, keep `effects`

Signals give typed payloads, listener discovery, the signal path and
`mix ash.signals`. `AshOban.Signals` gives the durable enqueue in the
emitting transaction. The kernel adds what it lacks: a receipt row
`(signal_id, listener)` written in the listener's transaction, checked
before the listener runs, so a repeated job is a no-op for a listener that
writes only to the repo. A listener that calls outside the repo is a
declared effect, not a listener (FR-023). External effects keep their own
section because FR-023 checks their targets.

Alternatives: a delivery over `Lagrange.Outbox` (rejected: the outbox runs
the effect and marks it done in a second step, so it has the same repeat,
and it would duplicate what `ash_oban` ships); listeners idempotent by hand
(rejected: every listener re-solves it, and a missed one is a double
write); extend `effects` to call Ash actions (rejected: duplicates signal
declarations and loses the listener graph).

### D2. Same commit across domains is a Reactor

An inline listener in another domain hides a cross-domain write inside an
action that reads as local. A Reactor or a posting engine names the
operation and its compensation. The check enforces it by reading listener
declarations, which Spark already knows.

Alternatives: allow it with a warning (rejected: the posting rule in
accounting is exactly the case where hidden writes give wrong balances).

### D3. PubSub check mirrors FR-020

FR-020 forbids hand subscriptions inside live views; this check forbids
subscriptions outside them. Together a PubSub topic has one kind of
reader.

### D4. The tenant joins the outbox identity

A key such as a period or a report name is natural per tenant. The
identity becomes `[:tenant_id, :effect, :key]` with nulls not distinct, so
a platform entry with no tenant keeps its uniqueness. The migration drops
and recreates the unique index; no rows change.

## Reuse record

- `Lagrange.Outbox` and its `RunEffect` worker: reused for effects; its
  identity gains the tenant.
- `Ash.Signals` (Ash 3.37.2, in `mix.lock`): reused.
- `AshOban.Signals` (ash_oban 0.10): adopted as the delivery; the kernel
  adds the receipt.
- Ash notifiers: kept for PubSub to views; not a candidate for durable
  reactions.
- `Reactor`: reused for same-commit cross-domain work.
- The FR-023 source check: reused as the shape of the two new checks.

Enforcement: the delivery is the only way to get after-commit listener
runs; the two source checks fail precommit outside their allowances; the
listing makes every commit point visible in review.

## Risks / Trade-offs

- `Ash.Signals` is new in Ash. A breaking change upstream lands in one
  module. The pin in `mix.lock` and the conformance tests for the
  delivery catch it.
- The `ash_oban` upgrade from 0.8 to 0.10 touches every package that
  declares triggers. Its changelog and the existing trigger tests gate it;
  the upgrade can land as its own step before the delivery.
- Two things called signals (Ash's and the engine's flow signals). The
  guides and `mix lagrange.signals` name only Ash's.
- A job and a receipt per durable listener add two rows per emission. The
  load is not measured; the delivery is opt-in per listener, and receipts
  are pruned with the outbox retention.

## Open Questions

- Should the durable delivery batch signals for one listener in one
  transaction (`batch?` listeners), or run each separately?
- Does the receipt wrapper belong upstream in `ash_oban` as an option?
- Is `mix lagrange.signals` a wrapper over `mix ash.signals` or a separate
  listing?
