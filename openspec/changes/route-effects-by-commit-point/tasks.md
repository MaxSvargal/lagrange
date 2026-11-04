## 1. Outbox key per tenant

- [ ] 1.1 Change the outbox identity to `[:tenant_id, :effect, :key]` with `nils_distinct?: false` and generate its migration; verify `platform/FR-126/S1` and `S2`; oracle: leaving nulls distinct records two platform entries for one effect and key, and keeping `[:effect, :key]` drops S1's tenant B entry as `:duplicate`.

## 2. Durable delivery

- [ ] 2.1 Add `Lagrange.Outbox.ActorPersister` over `Lagrange.Scope.ActorSource`; verify with a unit test that stores a user and looks it up again; oracle: storing the user struct instead of its reference returns a map a policy cannot match.
- [ ] 2.2 Add `Lagrange.Outbox.SignalReceipt` with the `(signal_id, listener)` identity, `:record`, `:prune` at the outbox retention, and its migration; verify with `mix ash.codegen --check`.
- [ ] 2.3 Add `Lagrange.Outbox.SignalDelivery` inserting one job per listener and signal in the emitting transaction, unique by listener and `signal_id`, with the signal path, tenant and stored actor; verify `platform/FR-121/S1` with the FR-022 capture; oracle: inserting the job after commit leaves a job for S1's rolled-back posting.
- [ ] 2.4 Add `Lagrange.Outbox.SignalWorker` running the receipt check, `Ash.Signals.run_listener/3` and the receipt insert in one transaction; verify `platform/FR-121/S2` and `S3`; oracle: inserting the receipt before the listener runs, outside its transaction, leaves a receipt for S3's failed listener and the retry skips it.

## 3. Commit points

- [ ] 3.1 Add `mix lagrange.signals`, one row per listener with its emitter, domain, delivery and commit point; verify `platform/FR-122/S2`; oracle: classing every non-inline delivery as the same commit shows S2's listener at the same commit.
- [ ] 3.2 Add the listener check reporting an inline listener whose domain differs from its emitter's, with the allowance `ops/baselines/signal_listeners.tsv` and a precommit step in `Ops.Gates`; verify `platform/FR-122/S1`; oracle: comparing the listener's domain with the signal module's instead of the emitting resource's passes S1's `Ledgers` listener.

## 4. PubSub readers

- [ ] 4.1 Add `Lagrange.Resource.PubSub.Check` and `mix pubsub.check`, reporting a subscription to a resource's topic outside a live view or live component with its module and line; verify `platform/FR-120/S1` and `S2`; oracle: matching any `Phoenix.PubSub.subscribe` call, view or not, reports S2's live view.
- [ ] 4.2 Seed `ops/baselines/pubsub_check.tsv` from the first run over the packages, each row with a reason, and add the precommit step in `Ops.Gates`; verify with `mix pubsub.check` exiting 0 on the repo and `mix gates.check`.

## 5. Guides

- [ ] 5.1 Write the four commit points in the kernel's `usage-rules/effects_and_webhooks.md`, naming `Ash.Signals` apart from `Lagrange.Engine.Flow.Signals`; verify with `mix docs.rules`.

## 6. Gates

- [ ] 6.1 Run `mix precommit` and `openspec validate route-effects-by-commit-point --strict`.
