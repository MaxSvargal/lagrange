## Why

The platform measures itself well and its outcomes hardly at all.
`lagrange_observability` derives a span and metrics from every
declaration, judges objectives, ingests OTLP and counts funnel steps on
committed actions (`observability/FR-001` to `FR-008`). Two kinds of
figure are missing:

- **What a product learns about its tenants.** Revenue, its movements and
  churn are not derived, though billing holds every fact they need
  (`packages/lagrange_billing/lib/lagrange/billing/subscription.ex:78-129`,
  `subscription_charge.ex`, `credit_purchase.ex`). Funnel events carry the
  tenant and the actor's kind but no actor
  (`observability/FR-008`), so there are no cohorts.
- **What a tenant learns about its own visitors and customers.** Nothing.
  Funnel events and rollups are read by operators only
  (`packages/lagrange_observability/lib/lagrange/observability/funnel_event.ex`,
  `hour_rollup.ex:24-26`), and a site or app built on the platform has no
  page views, conversions, orders or revenue to show its owner.

The platform already sees the facts: requests at the seam, committed
actions, payments, usage. Every product that wants these figures writes
its own collection today, or goes without.

## What Changes

This change records the direction and the decisions. Nothing is built
from it; each piece splits into its own change (tasks.md, section 3).

- **Two levels, one mechanism.** The product level measures a product's
  tenants and is read by its operators. The tenant level measures a
  tenant's visitors and customers and is read by the tenant's members.
  Both use one event model and one way to define a metric.
- **Collected with no code.** The request seam counts page views without
  cookies; committed actions, payments and usage become events from their
  declarations. Applications with their own code emit OpenTelemetry to an
  endpoint named by an environment variable.
- **Metrics as data.** A metric is a declaration: a kind, an event family,
  filters, bounded dimensions and a window. The package that owns the
  facts ships the definitions: billing for revenue, accounts for activity.
- **Tenant figures stay with the tenant.** They live in the project's own
  database, are read through a handle scoped to one tenant, and leave
  with an export.
- **Mechanisms in Lagrange, screens in the product.** Lagrange collects,
  stores and serves the figures. Each product draws its own dashboards.

## Capabilities

### New Capabilities

None. Each split-out change names its own.

### Modified Capabilities

- `observability`: metric declarations, the tenant level and its scoped
  read, written as requirements by the follow-up changes.
- `billing`: derived revenue metrics, by its follow-up change.

## Impact

- `lagrange_observability`: metric definitions, tenant-level storage, the
  scoped read.
- `lagrange_billing`: revenue and churn definitions.
- `lagrange_kernel` accounts: activity events with a pseudonymous actor.
- The request seam: a cookieless page-view event.
- `lagrange_admin_kit`: product-level business panels beside
  `observability/FR-009`'s dashboard.

## Non-Goals

- A general product analytics tool. Session replay, heatmaps, free-form
  event exploration and ad attribution stay out. A tenant that needs them
  sends its OpenTelemetry to its own tools.
- A/B testing. It is a later decision (tasks.md, 1.5).
- Dashboards in Lagrange for tenants. Products draw them.
- Personal data in events. Identifiers only, as `observability/FR-001`
  already holds.

## Assumptions

- Aggregate counting without cookies and without storing IP addresses
  needs no consent banner in the EU. This is the stance of Plausible and
  Fathom, not legal advice; task 2.3 checks it.
- Postgres holds the volumes of the first year. Task 2.1 measures it.

## Consumers

- Axonn: `apps/axonn/lib/axonn/application/funnel_store.ex` writes
  funnel steps today. It derives site funnels from its manifest, emits
  OpenTelemetry from generated applications, and shows owners their figures in Studio; its
  `run-simple-projects-on-the-platform` change holds those parts.
  Cost: a mapping from manifest actions to events and the owner screens.
  Escape hatch: without the mapping it still gets page views and the
  product-level panels.
- Reelsberry: gets revenue, churn and activity panels from its existing
  billing and accounts.
  Cost: none; the panels appear with a pin bump.
  Escape hatch: a product that declares no `metric` sees only the
  standard definitions.
- RESHER: unaffected until it adopts billing.
