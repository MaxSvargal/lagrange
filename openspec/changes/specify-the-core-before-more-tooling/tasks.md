## 1. Gates

- [x] 1.1 Set every spec's row to its size today, rounded up, and make `spec_bytes` end `warned` on an overage or a missing row; verify `testing/FR-932/S1` and `S2`, and `mix prepush`.
  Fault-injection: `reset/1` left as the old lower-only `write/1`; the reset test fails on the missing webhooks row.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/spec_bytes_test.exs`.
  Deferred: `mix prepush`, skipped by the owner's time rule for this run.
- [x] 1.2 Add the freeze pass, without declaring any capability frozen yet; verify `testing/FR-931/S1` and `S2`.
  Fault-injection: the `length(added) <= removed` clause returning findings for every delta; the removal test fails.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/openspec/freeze_test.exs`.

## 2. Link

- [x] 2.1 Link webhooks' 14 scenarios; verify the baseline row is gone; oracle: a scenario with no possible test gets deleted, with a reason.
  13 of 14 linked and out of the baseline. `webhooks/FR-004/S3` has no possible test; its deletion goes to the owner as `scr/001-webhooks-fr-004-s3-has-no-subject.md`, and its row stays until then.
  Fault-injection: `Lagrange.Webhooks.Inbound` reading no declared source; the second product's listed source fails with a `KeyError` instead of `200`.
  Caught-by: `packages/lagrange_web_kit/test/lagrange_web/controllers/webhook_route_test.exs`.
- [x] 2.2 Link billing's 47 scenarios, in as many sessions as they need, and split the task if a test is missing; verify the same way.
  25 of 47 linked and out of the baseline. `billing/FR-016/S3` goes to the owner as `scr/002-billing-fr-016-s3-has-no-provider-cancel.md`, `billing/FR-009/S2` as `scr/003-billing-fr-009-s2-is-a-product-screen.md`; their rows stay. The other 20 split into 2.3.
  Fault-injection: seven faults in `Subscriptions` and `Payments` (no live-subscription refusal, no checkout reuse, provider start inside the lock, a canceled checkout kept pending, no conversion, a paid charge applied twice, the chosen provider ignored); each fails its scenario's test and only that one. Also `sold_by_contact?/1` always false, a 60-second-ahead signature refused, a publishable key read as live.
  Caught-by: `packages/lagrange_billing/test/lagrange/billing/checkout_test.exs`, `packages/lagrange_billing/test/lagrange/billing/seed_plans_test.exs`, `packages/lagrange_payments/test/webhook_test.exs`, `packages/lagrange_payments/test/providers/stripe_test.exs`.
- [ ] 2.3 Link billing's 20 scenarios 2.2 left: `FR-001/S1`, `FR-002/S2`, `FR-003/S1`, `FR-003/S2`, `FR-004/S2`, `FR-004/S3`, `FR-010/S1`, `FR-021/S1`, `FR-022/S1`, `FR-023/S1`, `FR-023/S2`, `FR-025/S1`, `FR-026/S1`, `FR-028/S1`, `FR-028/S2`, `FR-029/S1` to `S4`, `FR-031/S1`; verify the same way.

## 3. Write the core

- [x] 3.1 Read the engine's published surface, list behaviour with no requirement, and open a change for the first group; verify the list is saved and the change passes `openspec validate`.
  Saved as `residue/engine.md`: 129 public or extension modules, 94 citing no `engine` requirement, in ten groups. The first, how a run stops and hears a person, is `specify-how-a-run-stops-and-hears-a-person` (`engine/FR-564` to `FR-567`, the next free ids by `mix gatehouse.openspec.id_next engine`); `openspec validate specify-how-a-run-stops-and-hears-a-person --strict` passes.
  Group 5, flow retry and compensation, is paused: `Deferred:` in `residue/engine.md`; it waits for `run-a-flow-through-one-deep-interface`, which reshapes it.
- [x] 3.2 Do the same for web shell and hosting; verify the same way.
  Saved as `residue/web-shell.md` (86 public or extension modules, 76 citing no `web-shell` requirement, nine groups) and `residue/hosting.md` (104, 90 citing no `hosting` or `hosting-routing` requirement, eleven groups). The first groups are `specify-what-the-web-edge-promises` (`web-shell/FR-421` to `FR-423`; first drafted as `FR-418` to `FR-420`, which `draw-every-record-page-as-a-screen` on `main` also claims) and `specify-what-a-restore-trusts` (`hosting/FR-003` to `FR-006`), ids from `mix gatehouse.openspec.id_next`; both pass `openspec validate --strict`.
  Web shell groups 3, 4, 5 and 8 (composer, rail, tiers, wording) are paused: `Deferred:` in `residue/web-shell.md`; they wait for `split-the-core-from-the-agent-studio`, which moves those studio modules.
- [x] 3.3 Record a decision on `lagrange_site` and `browser`, ids or an accepted exemption; verify by a line in `docs/agents/codemap.md`.

## 4. Freeze

- [ ] 4.1 After this change set's testing ids archive, declare `testing` and `verification` frozen; verify `mix openspec.check`.
  Deferred: waits on this change set's testing ids archiving (design D1).

## 5. Owner answers

- [ ] 5.1 {person: person/001-the-owner-answers-scr-001-webhooks.md} The owner answers `scr/001-webhooks-fr-004-s3-has-no-subject.md`, `scr/002-billing-fr-016-s3-has-no-provider-cancel.md` and `scr/003-billing-fr-009-s2-is-a-product-screen.md`, each by writing its decision and date in the SCR; the spec and contract edits each answer names follow as their own task. Verify: each answered scenario's row leaves `ops/baselines/unlinked_scenarios.baseline` and `mix openspec.check` passes; oracle: dropping a scenario's row without linking or moving the scenario fails `mix openspec.check` with an unlinked finding.
  Deferred: a person decides; agents do not answer an SCR.
  Answered 2026-11-05 (owner) in each SCR's `## Decision`; the edits follow as tasks 6.1 to 6.6, and this task's verify passes once they land.
- [ ] 5.2 {person: person/002-close-2-3-before-the-baseline.md} Close 2.3 before the baseline rows' debt date (2027-01-27): link the 20 billing scenarios or record each as an SCR. Verify: `mix openspec.check` reports no billing row in the baseline; oracle: a billing row dropped while its scenario is still unlinked fails it.
  Deferred: 2.3 is open; this task holds its date.

## 6. Apply the owner's answers

- [ ] 6.1 At archive, apply SCR-001 in the archive commit: key the tests of `webhooks/FR-004/S1` and `S2` in `packages/lagrange_kernel/test/lagrange/promoted/deliver_signed_webhooks/inbound_test.exs` as `webhooks/FR-006/S1` and `S2`, cite `webhooks/FR-006` in the moduledocs of `Lagrange.Webhooks`, `Lagrange.Webhooks.Inbound`, `Lagrange.Webhooks.InboundReceipt`, `Lagrange.Webhooks.Effects.HandleInbound` and `LagrangeWeb.WebhookController`, drop the row of `webhooks/FR-004/S3` from `ops/baselines/unlinked_scenarios.baseline`, and run `mix gatehouse.openspec.lock --write`; verify `mix openspec.check` reports no `webhooks/FR-004` key, no stale row, and `webhooks/FR-006/S1` and `S2` linked; oracle: archiving without the retag fails `mix openspec.check` with an orphan key `webhooks/FR-004/S1` and an unlinked `webhooks/FR-006/S1`.
- [ ] 6.2 Write `billing/FR-001/S2` first in `packages/lagrange_payments/test/provider_cancel_test.exs` against each provider's HTTP stub, no live host, then add the optional `cancel/1` callback to `LagrangePayments.Provider`: Stripe expires the Checkout Session, AmeriaBank and YooKassa cancel the order, and a provider that does not export it is not called; a provider's refusal (an order already paid or expired) answers `{:error, reason}`, never raises. Verify `billing/FR-001/S2`; oracle: Stripe canceling the PaymentIntent in place of expiring the session fails S2's request check, and calling `cancel/1` without `function_exported?/3` fails S2's last provider with `UndefinedFunctionError`.
- [ ] 6.3 When a checkout for another plan abandons the open one, ask its provider to end it through `cancel/1` after the checkout lock is released and outside any transaction (`billing/FR-027`); a failed or missing cancel is logged and never refuses the new checkout, since 6.4 covers a late payment. Verify the provider-ending half of `billing/FR-016/S3` in `packages/lagrange_billing/test/lagrange/billing/checkout_test.exs` with a test provider that records its calls; oracle: calling `cancel/1` inside the lock fails the `billing/FR-027` test, and refusing the new checkout on a cancel error fails S3.
- [ ] 6.4 Refund a payment that reaches an abandoned checkout: `Subscriptions` treats a paid notification for an `:abandoned` start charge as it treats one for an already subscribed organization (refund, no subscription, the reason on the charge), once per payment. Write `billing/FR-016/S3`'s late-payment half first; verify `billing/FR-016/S3` and that `S1`, `S2` and `S4` still pass, and drop the row of `billing/FR-016/S3` from `ops/baselines/unlinked_scenarios.baseline`; oracle: starting the subscription for an abandoned charge fails S3 with a Pro subscription, and the same paid notification delivered twice must refund once (two refund calls fail it).
- [ ] 6.5 Write `billing/FR-009/S2` first in `packages/lagrange_billing/test/lagrange/billing/plan_choices_test.exs`, then add `Lagrange.Billing.plan_choices/1`: every plan of the price list in order with its price and credits, each marked `:current`, `:upgrade`, `:downgrade` or `:contact`, reusing `upgrade_plans/1`'s currency filter and `sold_by_contact?/1`. Verify `billing/FR-009/S2` and that `billing/FR-009/S1` still passes, and drop the row of `billing/FR-009/S2` from `ops/baselines/unlinked_scenarios.baseline`; oracle: ranking by key instead of by price marks Business a downgrade of Pro and fails S2.
- [ ] 6.6 Run `mix precommit`, `mix openspec.check` and `openspec validate specify-the-core-before-more-tooling --strict`.
