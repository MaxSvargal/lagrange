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
- `AshOban.Signals` (ash_oban 0.10.3, in the hex cache) inserts an Oban
  job in the emitting transaction, unique by `signal_id` by default, and
  its worker runs the listener through `Ash.Signals.run_listener/3`, which
  calls a generic listener action with the signal struct as its argument.
  Lagrange locks ash_oban 0.8.14; every package requires `~> 0.8` (`~>
  0.4` in `lagrange_hosting`), which admits 0.10, and RESHER locks 0.10.2.
- `AshOban.store_actor/3` and `AshOban.lookup_actor/3` take an
  `AshOban.ActorPersister`. `act-for-a-person-through-ash-actions`
  configures the kernel's `Lagrange.Accounts.ActorPersister`; the
  engine's triggers set `actor_persister(:none)`.
- Listeners run with the emitter's actor and tenant.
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

### D1. `AshOban.Signals` delivers; a kernel listener wrapper keeps the receipt

Lagrange moves to ash_oban 0.10.3, the latest 0.10 in the hex cache, in
its own commit before the signal work. A durable listener declares
`delivery: {AshOban.Signals, opts}`: the job is inserted in the emitting
transaction, unique by `signal_id` while incomplete, with the signal
path, the tenant and the actor stored through `AshOban.store_actor/3`.
The actor persister is the one `act-for-a-person-through-ash-actions`
configures, `Lagrange.Accounts.ActorPersister`; there is no second one. A
durable listener's stored actor carries no tenant, since the job keeps
the tenant apart, so its lookup reloads the user without the membership
check.

The receipt lives in the listener, not the delivery. A listener is a
generic action whose implementation is `use Lagrange.Outbox.Listener`. Its
`run/3` opens one repo transaction: it looks for a
`Lagrange.Outbox.SignalReceipt` of `(signal_id, listener)` and answers
`:ok` if one exists; otherwise it runs the body and inserts the receipt. A
body error rolls the receipt back with the body's writes, the action
answers the error, and Oban retries the job under the same stored tenant
and actor. The listener's name in the receipt is its resource and action.

Why: the first draft built its own `SignalDelivery` and `SignalWorker`
because `AshOban.Signals` hard-codes its worker. The receipt does not need
the worker: the worker runs the listener's action, and the action can
hold the receipt. Putting it there is less code we own, and keeps
ash_oban's uniqueness, its Pro chunk workers, its telemetry and its
upgrades (decided by the owner on 2026-11-05). A listener that calls
outside the repo is a declared effect, not a listener (FR-023). External
effects keep their own section because FR-023 checks their targets.

The fallback, keeping 0.8.14 and a kernel worker, applies only if the
upgrade is blocked by a failing compile or test; it was not.

The test for S1 rolls the posting back in an enclosing transaction and
mutates the listener to the inline delivery, which runs it before the
commit. An `:after_transaction` emit is not a usable mutation: inside an
enclosing transaction it still runs before that transaction ends and
rolls back with it, and a failing outermost action emits nothing. Its
real loss, a node that stops between the commit and the insert, is not
reachable from a test (checked 2026-11-05).

Alternatives: a kernel delivery and worker on Ash's delivery API (the
first draft; rejected as above); `AshOban.Signals` with no receipt
(rejected: every listener re-solves its repeat, as RESHER's change 155
does per handler); a delivery over `Lagrange.Outbox` (rejected: the outbox
runs the effect and marks it done in a second step, so it has the same
repeat); extend `effects` to call Ash actions (rejected: duplicates signal
declarations and loses the listener graph).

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
point: Ash's inline delivery is the same commit, `AshOban.Signals` is
after commit, any other is listed as unknown.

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

Settled while building it (2026-11-05): the check reads the prefixes from
the `pub_sub` sections in the source it scans, a declared `prefix` or else
each `publish` topic's first literal, so it needs no compile and a product
scans its own resources with its own subscribers. A topic resolves through
a string, `"prefix:" <> rest`, an interpolation or a module attribute of
the same module; a topic a function returns is not resolved. Like the
listener check, the step fails on a new finding or a stale allowance line,
as FR-120 says. Lagrange names no subscribe helper: `Lagrange.Engine.Events.join/1`
carries any topic, and `RunFeed` calls it from inside the view's process.
The first run over `packages/*/lib` found nothing, so the allowance has no
row.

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
- `Ash.Signals` (Ash 3.37.2, in `mix.lock`): reused.
- `AshOban.Signals` (ash_oban 0.10.3): reused as the durable delivery,
  with its worker, uniqueness and telemetry (D1).
- `Lagrange.Accounts.ActorPersister`: reused from
  `act-for-a-person-through-ash-actions`; no second persister.
- Ash notifiers: kept for PubSub to views; not a candidate for durable
  reactions.
- `Reactor`: reused for same-commit cross-domain work.
- `Effects.Check` and its allowance: reused as the shape of the two new
  checks.

Enforcement: `AshOban.Signals` with `Lagrange.Outbox.Listener` is the
only way to get after-commit listener runs; the two checks fail precommit outside their allowances; the listing
makes every commit point visible in review.

## Risks / Trade-offs

- `Ash.Signals` is new in Ash. A breaking change upstream lands in one
  module. The pin in `mix.lock` and the delivery's tests catch it.
- A durable listener that forgets `use Lagrange.Outbox.Listener` runs
  without a receipt. The listing shows each durable listener's
  implementation, so review sees it.
- The ash_oban upgrade moves every package from 0.8.14 to 0.10.3 at once.
  The package suites run on it before the signal work starts.
- Two things called signals (Ash's and the engine's flow signals). The
  guides and `mix lagrange.signals` name only Ash's.
- A job and a receipt per durable listener add two rows per emission. The
  load is not measured; the delivery is opt-in per listener, and receipts
  are pruned with the outbox retention.

## Open Questions

Settled here:

- No batching: each signal runs its listener in its own job and
  transaction. A `batch?: true` listener with Pro chunks needs a receipt
  per signal in the batch; it waits for a listener that needs it.
- The receipt stays in the kernel, in the listener's action, so the
  delivery is ash_oban's unchanged.
- `mix lagrange.signals` is a separate listing that reads
  `Ash.Resource.Info`, one row per listener with its commit point.
