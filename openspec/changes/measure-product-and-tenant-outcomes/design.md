## Context

`lagrange_observability` already has:

- a catalog of every event the platform emits, one family per
  declaration (`packages/lagrange_observability/lib/lagrange/observability/catalog.ex`);
- metric names derived from declarations, with bounded tags
  (`metrics.ex`, `observability/FR-002`);
- minute and hour rollups, day partitions and raw retention
  (`hour_rollup.ex`, `partitions.ex`);
- objectives with burn and error budget (`objectives.ex`,
  `observability/FR-005`);
- OTLP/HTTP ingest under a source's bearer token (`ingest.ex`, `otlp.ex`,
  `observability/FR-015`, `FR-023`);
- funnel steps declared on an action and counted on commit, in
  `Lagrange.Resource.Objectives`
  (`packages/lagrange_resource/lib/lagrange/resource/objectives.ex:46`,
  `observability/FR-008`);
- an operators' dashboard (`observability/FR-009`).

Two limits shape this design. Rollup tags never hold a tenant id
(`hour_rollup.ex:26`), which keeps cardinality bounded. Funnel events are
"platform counts read by operators, never by a tenant"
(`funnel_event.ex`).

## Goals / Non-Goals

Goals: product-level revenue, churn, activity and cohorts; tenant-level
traffic, conversions, orders and revenue; both collected with no code
where the platform sees the facts.

Non-goals: those of the proposal.

## Decisions

### D1. Two levels

| | Product level | Tenant level |
|---|---|---|
| Measures | a product's tenants | a tenant's visitors and customers |
| Example | Axonn's paying workspaces | the orders on one Axonn site |
| Read by | the product's operators | the tenant's members, and agents acting for them |
| Stored in | the platform plane (ADR 0003) | the project's own database |
| Shown in | the admin console | the product's own screens |

One event model and one metric declaration serve both. Only the store and
the reader differ.

### D2. What is collected with no code

Product level:

- **Activity.** Sign-up, first sign-in, a member's active day, an
  invitation. Accounts emits them from its actions. The actor is a
  pseudonymous key (D4).
- **Revenue.** Billing derives monthly recurring revenue and its
  movements from subscription states and charges: new, expansion,
  contraction, churn and reactivation. It also derives trial-to-paid
  conversion, failed and recovered payments, and credit-pack revenue.
  The definitions follow the usual SaaS ones, as ChartMogul and Stripe
  Billing publish them.
- **Cost.** Metering's consumption per tenant, set against its revenue,
  gives a gross margin per tenant.
- **Declared funnels.** As today (`observability/FR-008`).

Tenant level:

- **Traffic.** The request seam counts each page view. It records the
  path, the referrer's host, UTM fields, device class and country. A
  visitor is a hash of the IP address, user agent and site under a salt
  that changes daily, which is the method Plausible publishes. No cookie
  is set and no IP address is stored. The hash is computed at the seam,
  the only place that sees the address (rule 1 of
  `keep-the-core-compact`).
- **Conversions.** A product maps its own write paths to events. Axonn
  maps each manifest action (`create:X`), checkout and upload, so a
  site's funnel from page to action to payment exists without setup.
- **Applications with code.** They emit OpenTelemetry to
  `OTEL_EXPORTER_OTLP_ENDPOINT` with the project's source token, and the
  existing ingest takes them. After an export the variable points at the
  customer's own collector. No Lagrange code is in the application.

### D3. Metrics as data

A metric declares:

- a kind: count, distinct actors, sum, ratio, funnel or retention cohort;
- an event family from the catalog;
- filters;
- dimensions from a bounded list;
- a window.

The package that owns the facts ships the standard definitions, so each
fact is written once:

- billing: recurring revenue, churn, average revenue per tenant, lifetime
  value;
- accounts: active tenants and members, activation;
- the product: its own metrics, on top of these.

This is the declaration's third user, which ADR 0012 decision 2 asks for.
It extends `Lagrange.Resource.Objectives` beside `funnel`, rather than
adding a second DSL. Prior art for metrics as data: dbt MetricFlow and
Cube's semantic layer.

### D4. Actors and cohorts

A retention cohort needs a stable actor. Funnel events carry none today.

- Product level: the actor is an HMAC of the user id under one key per
  product, held by the platform plane. The key rotates only on
  compromise, because rotation breaks every cohort. Erasing an account
  deletes its events (task 1.3).
- Tenant level: anonymous visitors have no identity across days. Cohorts
  exist only for signed-in customers and for orders.

### D5. Storage and cardinality

- **Product level.** Events stay in their tables, keyed by tenant, as
  funnel events are now. A daily per-tenant rollup serves the panels. The
  hour rollups keep their rule of no tenant in tags.
- **Tenant level.** A partitioned event table and daily rollups in the
  project's own database, written through a repository handle scoped to
  that project. It leaves with the export's dump.
- **Postgres first.** A columnar store is a later decision. It is made
  only if task 2.1 shows Postgres cannot hold the volume.

### D6. Reading

- Operators read product-level figures in the admin console, beside
  `observability/FR-009`.
- A product reads tenant-level figures through a handle scoped to one
  tenant (rule 4 of `keep-the-core-compact`). Lagrange serves data, not
  screens.
- Agents read through the same handle. That is how ADR 0015's "improve by
  metrics" reaches the products: a designer can propose a change because
  a page's conversion fell.

### D7. Privacy

- Identifiers only, never content (`observability/FR-001`, `FR-008`).
- Visitors get no cookie, and their IP address is never stored. A visitor
  is identified only once signed in as the tenant's customer, or through
  an order (task 1.1).
- Raw events are kept 90 days and daily rollups 25 months, at both
  levels (task 1.2).
- Erasure removes a person's pseudonymous key and its events.
- Export carries the tenant level and none of the product level.

### D8. Placement

| Piece | Where | Why |
|---|---|---|
| Visitor hash and page-view event | request seam, core | only the seam sees the IP address (rule 1) |
| Event model, metric declarations, rollups, scoped read | `lagrange_observability` | the extension that already holds the catalog |
| Revenue and churn definitions | `lagrange_billing` | it owns subscriptions and charges (rule 8) |
| Activity events | kernel accounts | it owns sign-in and membership |
| Business panels | `lagrange_admin_kit` | the operators' console |
| Site funnels from the manifest, owner screens | Axonn | product policy (rule 2) |

### Reuse record

| Candidate | Verdict |
|---|---|
| `Lagrange.Observability` catalog and derived metric names | reused: events come from the catalog |
| `Lagrange.Resource.Objectives` `funnel` | reused: `metric` is a new entity beside it |
| OTLP ingest and source tokens | reused for applications with code |
| Rollups and day partitions | reused for the product level |
| `observability/FR-009` dashboard | reused: business panels go beside it |
| Billing's subscription, charge and credit resources | reused: revenue is derived from them |
| PostHog or Plausible, self-hosted | rejected as the store: a second database and plane for figures the platform already holds as events. Kept as prior art for the visitor hash |
| A separate analytics DSL | rejected: a second declaration of the same facts |

## Risks / Trade-offs

- Scope creep toward a full analytics tool. The non-goals bound it, and
  OpenTelemetry export is the release valve.
- Writes on the hot path. A page view must never slow or fail a request:
  it is buffered and dropped under pressure, and the loss is counted.
- Cardinality. Dimensions come from a bounded list, and a path is
  normalised to the declared route.
- Legal stance. Task 2.3 checks the cookieless assumption before any
  visitor data is collected.

## Migration Plan

1. Operator decisions (tasks section 1).
2. Checks (section 2).
3. Splits (section 3), product level first: it needs no new store.
   Revenue comes in two steps (task 1.4). The first is recurring revenue
   and its movements, churn and trial-to-paid conversion. The second is
   average revenue per tenant, lifetime value and gross margin.
4. A/B testing is a later change, after the tenant level (task 1.5).
