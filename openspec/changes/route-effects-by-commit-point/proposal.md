## Why

The platform already decides two of the four places a reaction can run:

- An external effect is declared on the resource and runs from the
  outbox after commit, at most once to success (`platform/FR-021`), and no
  external call runs inside a transaction (`platform/FR-023`).
- A live view keeps rows by folding PubSub notifications, and no live view
  subscribes by hand (`platform/FR-020`).

Two places have no rule:

- **A reaction inside the platform that may commit later**: a balance
  recalculated after a document changes, an issue opened after a report, a
  search index refreshed. Ash 3.37 ships `Ash.Signals`: actions `emit`
  signals and resources declare listeners with `signals_in`. Ash's own
  delivery, `Ash.Signals.Delivery.Inline`, runs the listener in the emitting
  phase, inside the transaction. `ash_oban` 0.10 ships `AshOban.Signals`, a
  delivery that inserts an Oban job in the emitting transaction, unique by
  the signal id, and runs the listener after commit
  (`ash_oban/lib/signals/signals.ex`), but its worker leaves no place for a
  receipt (design D1). Lagrange locks `ash_oban` 0.8.14. No package uses
  signals yet.
- **PubSub outside a view.** Nothing stops a background module from
  subscribing to a resource's topic and writing on each message. PubSub
  drops messages on a restart or a slow node, so such a writer loses work
  silently.

An accounting product (RESHER) has every kind: posting writes ledger
movements in the same commit, a recalculation may follow later, mail
leaves through the outbox, a screen refreshes over PubSub. Its rule
"operations across domains are a Reactor" covers only the first. Without
the other two, each module picks a mechanism by habit, and a lost
recalculation is a wrong balance.

## What Changes

- **One rule, four commit points.**
  - The same commit, one domain: an Ash change or an inline signal
    listener.
  - The same commit, more than one domain: a `Reactor` or a product's
    posting engine; never an inline listener in another domain.
  - After commit, inside the platform: a signal listener with the durable
    delivery.
  - After commit, outside the platform: a declared effect
    (`platform/FR-021`).
  - A view refresh: PubSub, folded by the view (`platform/FR-020`).
- **A durable delivery for `Ash.Signals`.** The kernel adds an
  after-commit delivery on Ash's delivery API and Oban, with the
  platform's queue, an actor persister and a receipt. The job is
  inserted in the emitting transaction; a rolled-back action leaves
  nothing. A job can run again after a crash between the listener's commit
  and the job's completion, so the delivery records a receipt keyed by the
  signal id and the listener in the listener's own transaction and skips a
  signal it has received. A listener that writes only to the platform's
  repo takes effect once per signal without its own key. The `effects`
  section stays as it is.
- **An outbox key is unique per tenant.** Two tenants that record an
  effect with the same key today collide on `[:effect, :key]`
  (`outbox/run.ex:203`), and the second effect is dropped as a duplicate.
  The identity gains the tenant.
- **PubSub is for views.** A module outside a live view does not subscribe
  to a resource's PubSub topic, outside a shrinking allowance.
- **A listing.** `mix lagrange.signals` lists each listener with its
  emitter, its domain and its commit point, and the check fails on an
  inline listener in a domain other than the emitter's.

The engine's own transitions become signals in
`split-the-flow-runtime-from-agent-words` (`engine/FR-559`), which uses the
delivery this change names.

## Non-Goals

- Replacing the `effects` section with signals. External effects keep
  their declaration and their in-transaction check.
- A general event bus or a broker. Signals are named per emitting
  resource, and Oban is the queue.
- Changing `platform/FR-020`: views keep folding PubSub.
- Renaming `Lagrange.Engine.Flow.Signals`, which is about signals to a run.
  The guides say which is which.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-120` (PubSub is for views),
  `platform/FR-121` (the durable delivery for signal listeners),
  `platform/FR-122` (the commit point check) and `platform/FR-126` (an
  outbox key is unique per tenant).

## Impact

The kernel adds a signal delivery, its worker, an actor persister and a
receipt resource, one listener check with `mix lagrange.signals`, and
`lagrange_resource` adds one source check with `mix pubsub.check`. The
`ash_oban` lock stays at 0.8.14. Two migrations: a receipt table keyed
by signal id and listener, and the outbox identity with the tenant.
Products that declare no signals are unchanged.

## Consumers

one (incubating)

RESHER locks `ash_oban` 0.10.2, and its change 155 plans listeners with
`AshOban.Signals` for the outcome of an external message and the end of a
flow run, each handler checking its own repeat; this delivery's receipt
replaces that check. The engine's signals (`engine/FR-559`) are listened
to through the same delivery, which makes the engine the second consumer.
