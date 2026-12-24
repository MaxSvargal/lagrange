## 1. Operator decisions

- [x] 1.1 Decide the visitor stance of D2 and D7: cookieless aggregate counting only, or identified visitors with consent. Verify the answer is recorded under this task. {no-behavior: a decision}
  - Decided 2026-11-23: Cookieless aggregate counting only. A visitor is identified only when signed in as the tenant's customer, and through orders.
- [x] 1.2 Decide the retention windows: raw events and daily rollups, at each level. Verify the answer is recorded under this task. {no-behavior: a decision}
  - Decided 2026-11-23: Raw events are kept 90 days and daily rollups 25 months, at both levels.
- [x] 1.3 Decide the pseudonymous actor key of D4: who holds it, how often it rotates, and what erasure removes. Verify the answer is recorded under this task. {no-behavior: a decision}
  - Decided 2026-11-23: One key per product, held by the platform plane. It rotates only on compromise, since rotation breaks cohorts. Erasing an account deletes its events.
- [x] 1.4 Decide the first business metrics: recurring revenue and its movements, churn, trial-to-paid conversion, average revenue per tenant, lifetime value, gross margin per tenant. Verify the answer is recorded under this task. {no-behavior: a decision}
  - Decided 2026-11-23: First: recurring revenue and its movements, churn, and trial-to-paid conversion. Second: average revenue per tenant, lifetime value and gross margin, which needs metering's cost data.
- [x] 1.5 Decide whether A/B testing enters a later change. Verify the answer is recorded under this task. {no-behavior: a decision}
  - Decided 2026-11-23: No. A/B testing is its own later change, after the tenant level exists.

## 2. Checks

- [ ] 2.1 Measure page views per managed-tier site per day, at p50 and p99, and the write cost of 500 project databases holding the tenant-level table on Postgres. Verify the figures are recorded as `MEASURED` rows in `docs/agents/measurements.md`. {no-behavior: a measurement}
  - Open 2026-11-24: the write cost is recorded at 5 and 20 databases, with the script `ops/scripts/tenant-metrics-write-cost.sh`. The run at 500 (host 217) and the page views per site (production) are the Mac orchestrator's.
- [ ] 2.2 Check that billing's facts give every movement of recurring revenue: plan price changes, proration, credit packs, currencies and refunds. Verify each gap is written down under this task. {no-behavior: a check}
  - Checked 2026-11-24 at 5c71a6149, paths under `packages/lagrange_billing/lib/lagrange/billing/`: billing does not hold every fact, against the proposal ("billing holds every fact they need"). Derivable today: a start, from its charge; the plan part of a renewal, from the charge's `amount` less `overage_amount` (`subscription_charge.ex:408-426`); credit packs, which live in tables of their own; the interval, which is always a month (`subscriptions.ex:448-449`). The gaps:
  - Gap: a plan change leaves no row with the old plan, the new plan and the date; `plan_id` is overwritten (`changes/change_plan.ex:25`), and a change that costs nothing has no charge.
  - Gap: the monthly price is read from the plan, whose `prices` are overwritten; neither the subscription nor a price history keeps it.
  - Gap: a cancellation keeps no date of its request, and its effective end is the row's `updated_at`; non-payment and choice share the one status, and `failure_reason` is cleared on recovery (`changes/renew.ex:120`).
  - Gap: no code sets `:trialing` (`subscription.ex:20` lists it), so trial-to-paid conversion, a first metric by decision 1.4, has no source. A question for the operator: define a trial, or drop the metric from the first set.
  - Gap: a subscription refund is not written to its charge, which stays `paid` (`subscriptions.ex:934-952`); a chargeback is not handled anywhere.
  - Gap: a reactivation is only a new row after a canceled one; an operator's credit or discount has no record; the rate stored on a charge is the checkout's, so one reporting currency needs a rate source.
- [ ] 2.3 Check the cookieless stance of the proposal's assumptions under GDPR and ePrivacy with the operator's counsel. Verify the answer is recorded under this task. {no-behavior: a check}
  - Prepared 2026-11-24, for the operator to put to counsel; not answered: (1) A visitor id is a hash of the IP address, the user agent and the site under a salt that changes daily and is then deleted; no cookie is set, no IP address is stored, nothing is read from the device beyond request headers. Is that access to information on terminal equipment under ePrivacy Article 5(3), given the EDPB's Guidelines 2/2023 on its scope? (2) Is the hash personal data within its day, and is legitimate interest enough as its basis? (3) Who is controller and who is processor between the tenant, the product and the platform, and does the data processing agreement say so? (4) Is 90 days of raw events, with path, referrer host, UTM fields, device class and country, proportionate? (5) Does any market served (France's CNIL exemption, Armenia, Russia) ask for a notice or an opt-out?

## 3. Split follow-ups

Each is its own change, drafted after the decisions it names.

- [ ] 3.1 Draft `declare-metrics-as-data`: the `metric` entity of D3 beside `funnel`, the kinds and bounded dimensions. Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft} {tier: standard}
- [ ] 3.2 Draft `derive-revenue-from-billing` (after 1.4 and 2.2). Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft} {tier: standard}
- [ ] 3.3 Draft `count-active-members-pseudonymously` (after 1.3). Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft} {tier: standard}
- [ ] 3.4 Draft `show-business-panels-to-operators`, beside `observability/FR-009`. Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft} {tier: standard}
- [ ] 3.5 Draft `count-page-views-at-the-seam` (after 1.1 and 2.3). Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft} {tier: standard}
- [ ] 3.6 Draft `keep-tenant-figures-in-the-project-database` with the handle scoped to one tenant (after 1.2 and 2.1). Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft}
- [ ] 3.7 In Axonn, add to `run-simple-projects-on-the-platform`: site funnels derived from the manifest, OpenTelemetry from generated applications, and the owner's screens in Studio. Verify that change's tasks name each. {no-behavior: a decision to draft} {tier: standard}

## 4. Gates

- [ ] 4.1 Run `mix openspec.check`. Verify it reports nothing about this change. {no-behavior: gate runs} {tier: standard}
