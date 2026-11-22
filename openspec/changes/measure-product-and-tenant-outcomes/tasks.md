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
- [ ] 2.2 Check that billing's facts give every movement of recurring revenue: plan price changes, proration, credit packs, currencies and refunds. Verify each gap is written down under this task. {no-behavior: a check}
- [ ] 2.3 Check the cookieless stance of the proposal's assumptions under GDPR and ePrivacy with the operator's counsel. Verify the answer is recorded under this task. {no-behavior: a check}

## 3. Split follow-ups

Each is its own change, drafted after the decisions it names.

- [ ] 3.1 Draft `declare-metrics-as-data`: the `metric` entity of D3 beside `funnel`, the kinds and bounded dimensions. Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft}
- [ ] 3.2 Draft `derive-revenue-from-billing` (after 1.4 and 2.2). Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft}
- [ ] 3.3 Draft `count-active-members-pseudonymously` (after 1.3). Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft}
- [ ] 3.4 Draft `show-business-panels-to-operators`, beside `observability/FR-009`. Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft}
- [ ] 3.5 Draft `count-page-views-at-the-seam` (after 1.1 and 2.3). Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft}
- [ ] 3.6 Draft `keep-tenant-figures-in-the-project-database` with the handle scoped to one tenant (after 1.2 and 2.1). Verify the draft passes `mix openspec.check`. {no-behavior: a decision to draft}
- [ ] 3.7 In Axonn, add to `run-simple-projects-on-the-platform`: site funnels derived from the manifest, OpenTelemetry from generated applications, and the owner's screens in Studio. Verify that change's tasks name each. {no-behavior: a decision to draft}

## 4. Gates

- [ ] 4.1 Run `mix openspec.check`. Verify it reports nothing about this change. {no-behavior: gate runs}
