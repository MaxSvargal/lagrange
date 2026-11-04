## Context

See proposal.md, Why. Facts that shape the design, checked against the
code on 2026-11-05:

- `Lagrange.Outbox` records an effect with its job in the caller's
  transaction, runs it at most once to success per name and key, retries
  and records attempts (`platform/FR-021`). `record/1` creates with
  `upsert_identity(:one_run_per_key)` and `return_skipped_upsert?: true`
  and answers `{:ok, :duplicate}` on a skipped upsert.
- The outbox identity is `[:effect, :key]` (`outbox/run.ex:203`) while the
  entry carries a `tenant_id` (nullable). `Lagrange.Outbox.Run` has
  `tenant_isolation isolated?(false)`: platform plumbing read by operators
  and the effects worker. `recorded?/2`, the callback the FR-022 test
  capture reads, filters by effect and key only.
- `Ash.Signals` ships in the locked Ash (3.37.2), with
  `Ash.Signals.Delivery.Inline` as its delivery and `mix ash.signals` as
  its listing. Its delivery API is public: `dump/3`, `load/3`,
  `dump_signal_path/1`, `load_signal_path/1` and `run_listener/3`, the
  last documented for "deliveries that run listeners later, for example
  in a job".
- Ash's guides point at-most-once messages after commit to notifiers, not
  signals. A reaction that must happen needs a durable delivery.
- `AshOban.Signals` (ash_oban 0.10.2, read in RESHER's deps) inserts an
  Oban job in the emitting transaction, unique by `signal_id` by default.
  Its `job/4` hard-codes `AshOban.Signals.Worker` (or a Pro chunk worker),
  and that worker reads delivery options only for a listener whose
  delivery is `{AshOban.Signals, opts}`. A receipt therefore cannot wrap
  it without forking the worker. Lagrange locks ash_oban 0.8.14; every
  package requires `~> 0.8` (`~> 0.4` in `lagrange_hosting`), which
  already admits 0.10 in a product's lock, and RESHER locks 0.10.2.
- `AshOban.store_actor/3` and `AshOban.lookup_actor/3` exist in 0.8.14
  and take an `AshOban.ActorPersister`. No package configures one; the
  engine's triggers set `actor_persister(:none)`.
- Listeners run with the emitter's actor and tenant. A stored actor must be
  a reference, reloaded through `Lagrange.Scope.ActorSource`, the seam
  `act-for-a-person-through-ash-actions` D1 adds.
- The source checks live in `lagrange_resource`: `Lagrange.Resource.
  Effects.Check` and `mix effects.check` (`platform/FR-023`), with the
  allowance `ops/baselines/effects_check.tsv`. Precommit steps are data in
  `Ops.Gates` (`ops/lib/gates.ex`). Today's `Phoenix.PubSub.subscribe`
  calls outside live views are `engine/events.ex:43,49`,
  `engine/runtime/watcher.ex:82`, `hosting/routing/pacing.ex:202`,
  `kernel/platform_drain.ex:91`, `web_kit/identity_announcement.ex:48,110`
  and `web_kit/live_auth.ex:17`; most are process topics, not a
  resource's.

## Goals / Non-Goals

Goals: every reaction has one obvious place, and a lost reaction is
impossible by construction. Non-goals beyond the proposal: no ordering
guarantee across listeners; a listener that needs order reads its state.

## Decisions

### D1. A kernel delivery on Ash's delivery API, with a receipt

The kernel adds `Lagrange.Outbox.SignalDelivery`, an
`Ash.Signals.Delivery`. `deliver/4` dumps the signals and inserts one Oban
job per listener and signal in the emitting transaction, with the signal
path, the tenant and the actor stored by `Lagrange.Outbox.ActorPersister`
(an `AshOban.ActorPersister` over `Lagrange.Scope.ActorSource`). The job
is unique by listener and `signal_id` while incomplete, as
`AshOban.Signals` does. Its worker, `Lagrange.Outbox.SignalWorker`, opens
one repo transaction: it looks for a `Lagrange.Outbox.SignalReceipt` of
`(signal_id, listener)`, and with none it loads the signals, reloads the
actor, runs `Ash.Signals.run_listener/3` and inserts the receipt. A
receipt found completes the job with no write; a listener error rolls the
receipt back with it, and Oban retries under the same stored tenant and
actor. Options are `queue`, `priority`, `max_attempts` and `tags`; no
chunks.

The first draft adopted `AshOban.Signals` and moved the repo to ash_oban
0.10. The worker it hard-codes leaves no place for the receipt, so this
change builds on the public API instead and leaves the ash_oban upgrade
out; when ash_oban takes a worker option or a run hook, the delivery can
delegate to it. A listener that calls outside the repo is a declared
effect, not a listener (FR-023). External effects keep their own section
because FR-023 checks their targets.

Alternatives: `AshOban.Signals` as it is (rejected: no receipt, so every
listener re-solves its repeat, as RESHER's change 155 does per handler);
a delivery over `Lagrange.Outbox` (rejected: the outbox runs the effect
and marks it done in a second step, so it has the same repeat); extend
`effects` to call Ash actions (rejected: duplicates signal declarations
and loses the listener graph).

### D2. Same commit across domains is a Reactor

An inline listener in another domain hides a cross-domain write inside an
action that reads as local. A Reactor or a posting engine names the
operation and its compensation. The check reads listener declarations
(`Ash.Resource.Info.signal_listeners/1`) and the emitters Ash's signal
graph finds, compares the listener's domain with each emitter's, and
reports an inline pair that differs. It lives in the kernel beside the
delivery, with `mix lagrange.signals`, and runs as a precommit step in
`Ops.Gates` with the allowance `ops/baselines/signal_listeners.tsv`.
The listing shows each listener's emitter, domain, delivery and commit
point: Ash's inline delivery is the same commit, the kernel's delivery
and `AshOban.Signals` are after commit, any other is listed as unknown.

Alternatives: allow it with a warning (rejected: the posting rule in
accounting is exactly the case where hidden writes give wrong balances);
wrap `mix ash.signals` (rejected: its output is a graph of signals, not a
row per listener with a commit point).

### D3. PubSub check mirrors FR-020

FR-020 forbids hand subscriptions inside live views; this check forbids
subscriptions to a resource's topic outside them. A topic is a resource's
when its first literal segment is a prefix some resource's
`Ash.Notifier.PubSub` publishes under, or when it goes through a
subscribe helper named in `config :lagrange_resource, :pubsub_check`.
A module is a view when it uses a live view or live component. The check
is `Lagrange.Resource.PubSub.Check` with `mix pubsub.check`, shaped like
`Effects.Check`, with the allowance `ops/baselines/pubsub_check.tsv`
seeded from its first run, each row with a reason, and a precommit step
in `Ops.Gates`. Together a PubSub topic has one kind of reader.

### D4. The tenant joins the outbox identity

A key such as a period or a report name is natural per tenant. The
identity becomes `[:tenant_id, :effect, :key]` with `nils_distinct?:
false`, so a platform entry with no tenant keeps its uniqueness. The
migration drops and recreates the unique index; no rows change.
`recorded?/2` keeps its meaning, "some tenant recorded it", so the
`Lagrange.Resource.Effects.Outbox` callback and the FR-022 capture do not
change. Identities are not contract vocabulary, so `platform/FR-126` S1
and S2 grade this.

## Reuse record

- `Lagrange.Outbox` and its `RunEffect` worker: reused for effects; its
  identity gains the tenant.
- `Ash.Signals` (Ash 3.37.2, in `mix.lock`): reused, its delivery API
  included.
- `AshOban.store_actor/3` and `lookup_actor/3`: reused for the actor.
- `AshOban.Signals` (ash_oban 0.10): considered and not adopted (D1); its
  uniqueness rule is copied.
- `Lagrange.Scope.ActorSource`: reused from
  `act-for-a-person-through-ash-actions`.
- Ash notifiers: kept for PubSub to views; not a candidate for durable
  reactions.
- `Reactor`: reused for same-commit cross-domain work.
- `Effects.Check` and its allowance: reused as the shape of the two new
  checks.

Enforcement: the delivery is the only way to get after-commit listener
runs; the two checks fail precommit outside their allowances; the listing
makes every commit point visible in review.

## Risks / Trade-offs

- `Ash.Signals` is new in Ash. A breaking change upstream lands in one
  module. The pin in `mix.lock` and the delivery's tests catch it.
- The kernel's worker repeats about forty lines of `AshOban.Signals.
  Worker` (fetch the listener, load, run). A change upstream is not
  picked up until the delegation lands.
- Two things called signals (Ash's and the engine's flow signals). The
  guides and `mix lagrange.signals` name only Ash's.
- A job and a receipt per durable listener add two rows per emission. The
  load is not measured; the delivery is opt-in per listener, and receipts
  are pruned with the outbox retention.

## Open Questions

Settled here:

- No batching: each signal runs its listener in its own job and
  transaction. Batching needs Oban Pro chunks and a receipt per signal in
  a batch; it waits for a listener that needs it.
- The receipt stays in the kernel. A worker option or run hook in
  ash_oban, proposed upstream, would let the delivery delegate.
- `mix lagrange.signals` is a separate listing that reads
  `Ash.Resource.Info`, one row per listener with its commit point.
