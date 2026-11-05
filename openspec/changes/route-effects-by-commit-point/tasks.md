## 1. Outbox key per tenant

- [x] 1.1 Change the outbox identity to `[:tenant_id, :effect, :key]` with `nils_distinct?: false` and generate its migration; verify `platform/FR-126/S1` and `S2`; oracle: leaving nulls distinct records two platform entries for one effect and key, and keeping `[:effect, :key]` drops S1's tenant B entry as `:duplicate`.
  Fault-injection: packages/lagrange_kernel/priv/repo/migrations/20261104222942_scope_outbox_key_to_tenant.exs -- the new index built with `nulls_distinct: true`
  Caught-by: packages/lagrange_kernel/test/lagrange/outbox/tenant_key_test.exs -- "a platform entry with no tenant stays unique by effect and key"

## 2. Durable delivery

- [x] 2.1 Move the `ash_oban` lock from 0.8.14 to 0.10.3 and fix what the upgrade breaks across packages, in its own commit; verify with the suites of the packages that use `AshOban` and `mix precommit`.
  Verified: kernel 885 passed, engine 724 (one known flaky stranded-run test, passes on `--failed`), billing 44, storage 213, observability 19, `mix precommit` ok. The `lagrange_hosting` suite does not start in this worktree (its dependency check reports `elixir_make` unavailable before compiling, as the untouched `lagrange_model_access` does); the root compile covers it. The update also moved oban to 2.24.2 and nimble_options to 1.2.0.
- [x] 2.2 Add `Lagrange.Outbox.SignalReceipt` with the `(signal_id, listener)` identity, `:record`, `:prune` at the outbox retention, and its migration; verify with `mix ash.codegen --check`.
  Verified: `mix ash.codegen --check` over every kernel domain reports nothing pending; the receipt's `:prune` schedule joins the platform's always-scheduled workers in `lagrange_hosting/test/lagrange/hosting/extension_test.exs`.
- [x] 2.3 Deliver a durable listener with `{AshOban.Signals, opts}`, its actor stored through `Lagrange.Accounts.ActorPersister`; verify `platform/FR-121/S1` with the FR-022 capture; oracle: emitting the signal after the transaction leaves a job for S1's rolled-back posting.
  Fault-injection: packages/lagrange_kernel/test/support/postings.ex -- the ledger's listener on the inline delivery (no `delivery:`), the same commit as the posting
  Caught-by: packages/lagrange_kernel/test/lagrange/outbox/durable_signal_test.exs -- "a rolled-back posting triggers no recalculation"
  Oracle note: the written oracle, an `:after_transaction` emit, is not observable here: with the posting inside an enclosing transaction the emit still runs inside it and rolls back with it, and a failing outermost action emits nothing. The inline delivery is the mutation that runs the listener before the commit (design.md, D1).
- [x] 2.4 Add `Lagrange.Outbox.Listener`, a generic action implementation running the receipt check, the body and the receipt insert in one repo transaction; verify `platform/FR-121/S2` and `S3`; oracle: inserting the receipt before the body runs, outside its transaction, leaves a receipt for S3's failed listener and the retry skips it.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/outbox/listener.ex -- the receipt inserted before `listen/3` runs, outside the body's transaction
  Caught-by: packages/lagrange_kernel/test/lagrange/outbox/durable_signal_test.exs -- "a failed listener leaves no receipt"

## 3. Commit points

- [x] 3.1 Add `mix lagrange.signals`, one row per listener with its emitter, domain, delivery and commit point (`AshOban.Signals` after commit); verify `platform/FR-122/S2`; oracle: classing every non-inline delivery as the same commit shows S2's listener at the same commit.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/outbox/signal_listing.ex -- `commit_point/1` answering `:same_commit` for every delivery
  Caught-by: packages/lagrange_kernel/test/lagrange/outbox/signal_listing_test.exs -- "the same listener with the durable delivery passes"
- [x] 3.2 Add the listener check reporting an inline listener whose domain differs from its emitter's, with the allowance `ops/baselines/signal_listeners.tsv` and a precommit step in `Ops.Gates`; verify `platform/FR-122/S1`; oracle: comparing the listener's domain with the signal module's instead of the emitting resource's passes S1's `Ledgers` listener.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/outbox/signal_listing.ex -- `emitter_domain` read from `entry.signal_module` instead of the emitting resource
  Caught-by: packages/lagrange_kernel/test/lagrange/outbox/signal_listing_test.exs -- "an inline listener in another domain is refused"

## 4. PubSub readers

- [x] 4.1 Add `Lagrange.Resource.PubSub.Check` and `mix pubsub.check`, reporting a subscription to a resource's topic outside a live view or live component with its module and line; verify `platform/FR-120/S1` and `S2`; oracle: matching any `Phoenix.PubSub.subscribe` call, view or not, reports S2's live view.
  Fault-injection: packages/lagrange_resource/lib/lagrange/resource/pubsub/check.ex -- `not view?(body)` replaced by `true || view?(body)`, so every module counts as outside a view
  Caught-by: packages/lagrange_resource/test/lagrange/resource/pubsub_check_test.exs -- "a live view's subscription is not a finding"
- [x] 4.2 Seed `ops/baselines/pubsub_check.tsv` from the first run over the packages, each row with a reason, and add the precommit step in `Ops.Gates`; verify with `mix pubsub.check` exiting 0 on the repo and `mix gates.check`.
  Verified: `mix pubsub.check 'packages/*/lib'` finds nothing and exits 0, so the allowance holds no row; the two resource topics (`studio`, `host_requests`) are read only by tests, and the other subscriptions are process topics. `mix gates.check` passes with the `pubsub_check` row in `docs/agents/gates.md`.

## 5. Guides

- [x] 5.1 Write the four commit points in the kernel's `usage-rules/effects_and_webhooks.md`, naming `Ash.Signals` apart from `Lagrange.Engine.Flow.Signals`; verify with `mix docs.rules`.
  Verified: `mix docs.rules` names a check for every rule; what it reports (byte rows of `docs/agents/*.md`, the rule count, the unenforced ceiling) is there on `main` too.

## 6. Gates

- [x] 6.1 Run `mix precommit` and `openspec validate route-effects-by-commit-point --strict`.
  Verified: `mix precommit` passes with the `pubsub_check` step; `openspec validate route-effects-by-commit-point --strict` reports the change valid.
